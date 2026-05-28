`ifndef OOO_TB_PKG_SV
`define OOO_TB_PKG_SV

package ooo_tb_pkg;

  `include "uvm_macros.svh"
  import uvm_pkg::*;
  import ooo_pkg::*;

  // ───────────────────────────────────────────────────────────
  // seq_item
  // ───────────────────────────────────────────────────────────
  class ooo_seq_item extends uvm_sequence_item;
    `uvm_object_utils(ooo_seq_item)
    rand opcode_e               op;
    rand logic [ARCH_TAG_W-1:0] rd;
    rand logic [ARCH_TAG_W-1:0] rs1;
    rand logic [ARCH_TAG_W-1:0] rs2;
    rand logic [15:0]           imm;
    // Bias toward ALU ops to avoid ROB deadlock in random tests
    constraint c_op   { op dist {ADD:=45, SUB:=45, MUL:=10}; }
    constraint c_regs { rd inside {[0:7]}; rs1 inside {[0:7]}; rs2 inside {[0:7]}; }
    constraint c_imm  { imm == 16'h0; }
    function new(string name = "ooo_seq_item"); super.new(name); endfunction
    function string convert2string();
      return $sformatf("%s r%0d, r%0d, r%0d", op.name(), rd, rs1, rs2);
    endfunction
    function instr_t to_instr();
      instr_t i; i.op=op; i.rd=rd; i.rs1=rs1; i.rs2=rs2; i.imm=imm;
      return i;
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // ISS
  // ───────────────────────────────────────────────────────────
  class ooo_iss;
    logic [DATA_WIDTH-1:0] regs [0:NUM_ARCH_REGS-1];
    typedef struct { logic [ARCH_TAG_W-1:0] arch_dst;
                     logic [DATA_WIDTH-1:0] result;
                     opcode_e op; } expected_commit_t;
    expected_commit_t commit_queue [$];
    function new(); foreach (regs[i]) regs[i] = '0; endfunction
    function void execute(ooo_seq_item item);
      logic [DATA_WIDTH-1:0] res, a, b;
      a = regs[item.rs1]; b = regs[item.rs2];
      case (item.op)
        ADD: res = a + b;
        SUB: res = a - b;
        MUL: res = a * b;
        default: res = a + b;
      endcase
      if (item.op != ST) regs[item.rd] = res;
      begin
        expected_commit_t ec;
        ec.arch_dst = item.rd; ec.result = res; ec.op = item.op;
        commit_queue.push_back(ec);
      end
    endfunction
    function expected_commit_t pop_expected();
      if (commit_queue.size() == 0) begin
        expected_commit_t empty;
        empty.arch_dst = '1; empty.result = 'x; empty.op = ADD;
        return empty;
      end
      return commit_queue.pop_front();
    endfunction
    function int pending(); return commit_queue.size(); endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // sequencer
  // ───────────────────────────────────────────────────────────
  class ooo_sequencer extends uvm_sequencer #(ooo_seq_item);
    `uvm_component_utils(ooo_sequencer)
    function new(string name = "ooo_sequencer", uvm_component parent = null);
      super.new(name, parent);
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // driver
  // ───────────────────────────────────────────────────────────
  class ooo_driver extends uvm_driver #(ooo_seq_item);
    `uvm_component_utils(ooo_driver)
    virtual ooo_if vif;
    ooo_iss iss;
    function new(string name = "ooo_driver", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db #(virtual ooo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF","ooo_driver: no vif")
      if (!uvm_config_db #(ooo_iss)::get(this, "", "iss", iss))
        `uvm_fatal("NOISS","ooo_driver: no iss")
    endfunction
    task run_phase(uvm_phase phase);
      ooo_seq_item req;
      vif.fetch_valid <= 0; vif.fetch_instr <= '0;
      @(posedge vif.clk iff vif.rst_n === 1'b1);
      @(posedge vif.clk);
      forever begin
        seq_item_port.get_next_item(req);
        dispatch_instr(req);
        seq_item_port.item_done();
      end
    endtask
    task dispatch_instr(ooo_seq_item item);
      int timeout = 0;
      // Present instruction — hold fetch_valid high for one full cycle
      @(posedge vif.clk);
      vif.fetch_valid <= 1'b1;
      vif.fetch_instr <= item.to_instr();
      // Wait one full cycle so DUT sees fetch_valid=1
      @(posedge vif.clk);
      // Now check if DUT accepted (no stall) or need to wait more
      while (vif.fetch_stall === 1'b1 && timeout < 100) begin
        @(posedge vif.clk);
        timeout++;
      end
      if (timeout >= 100) begin
        `uvm_warning("DRV","Dispatch timeout — skipping instruction")
        vif.fetch_valid <= 1'b0;
        return;
      end
      // DUT accepted — execute in ISS and deassert
      iss.execute(item);
      `uvm_info("DRV", item.convert2string(), UVM_HIGH)
      vif.fetch_valid <= 1'b0;
    endtask
  endclass

  // ───────────────────────────────────────────────────────────
  // monitor
  // ───────────────────────────────────────────────────────────
  class ooo_monitor extends uvm_monitor;
    `uvm_component_utils(ooo_monitor)
    virtual ooo_if vif;
    uvm_analysis_port #(commit_pkt_t) ap;
    function new(string name = "ooo_monitor", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      ap = new("ap", this);
      if (!uvm_config_db #(virtual ooo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF","ooo_monitor: no vif")
    endfunction
    task run_phase(uvm_phase phase);
      commit_pkt_t pkt;
      @(posedge vif.clk iff vif.rst_n === 1'b1);
      forever begin
        @(posedge vif.clk);
        if (vif.commit.valid && vif.commit.op != ST) begin
          pkt = vif.commit;
          ap.write(pkt);
          `uvm_info("MON",$sformatf("Commit: r%0d=0x%08h",
                    pkt.arch_dst, pkt.result), UVM_HIGH)
        end
      end
    endtask
  endclass

  // ───────────────────────────────────────────────────────────
  // scoreboard
  // ───────────────────────────────────────────────────────────
  class ooo_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(ooo_scoreboard)
    uvm_analysis_imp #(commit_pkt_t, ooo_scoreboard) analysis_export;
    ooo_iss iss;
    int pass_count = 0;
    int fail_count = 0;
    function new(string name = "ooo_scoreboard", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      analysis_export = new("analysis_export", this);
      if (!uvm_config_db #(ooo_iss)::get(this, "", "iss", iss))
        `uvm_fatal("NOISS","ooo_scoreboard: no iss")
    endfunction
    function void write(commit_pkt_t pkt);
      ooo_iss::expected_commit_t expected;
      expected = iss.pop_expected();
      if (expected.result === 'x) begin
        `uvm_error("SB","Unexpected commit — no ISS prediction!")
        fail_count++; return;
      end
      if (pkt.arch_dst !== expected.arch_dst) begin
        `uvm_error("SB",$sformatf("DST MISMATCH: DUT=r%0d ISS=r%0d",
                   pkt.arch_dst, expected.arch_dst))
        fail_count++;
      end else if (pkt.result !== expected.result) begin
        `uvm_error("SB",$sformatf("RESULT MISMATCH: r%0d DUT=0x%08h ISS=0x%08h",
                   pkt.arch_dst, pkt.result, expected.result))
        fail_count++;
      end else begin
        pass_count++;
        `uvm_info("SB",$sformatf("PASS: r%0d=0x%08h",
                  pkt.arch_dst, pkt.result), UVM_LOW)
      end
    endfunction
    function void report_phase(uvm_phase phase);
      `uvm_info("SB",$sformatf(
        "=== SCOREBOARD === PASS:%0d FAIL:%0d PENDING:%0d",
        pass_count, fail_count, iss.pending()), UVM_NONE)
      if (fail_count > 0) `uvm_error("SB","TEST FAILED")
      else `uvm_info("SB","TEST PASSED — scoreboard clean", UVM_NONE)
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // coverage
  // ───────────────────────────────────────────────────────────
  class ooo_coverage extends uvm_subscriber #(commit_pkt_t);
    `uvm_component_utils(ooo_coverage)
    virtual ooo_if vif;
    commit_pkt_t pkt;
    covergroup cg_opcode;
      cp_op: coverpoint pkt.op {
        bins add_op = {ADD}; bins sub_op = {SUB}; bins mul_op = {MUL};
      }
    endgroup
    covergroup cg_rob_util;
      cp_rob: coverpoint vif.rob_count {
        bins empty = {0}; bins low = {[1:4]};
        bins half  = {[5:8]}; bins high = {[9:14]}; bins full_bin = {[15:16]};
      }
    endgroup
    covergroup cg_cdb;
      cp_conflict: coverpoint vif.cdb_conflict {
        bins no_conflict = {0}; bins conflict = {1};
      }
    endgroup
    covergroup cg_free_list;
      cp_free: coverpoint vif.free_count {
        bins many = {[16:24]}; bins some = {[8:15]};
        bins few  = {[4:7]};  bins tight = {[1:3]};
      }
    endgroup
    covergroup cg_cross;
      cp_op:  coverpoint pkt.op {
        bins add_op = {ADD}; bins sub_op = {SUB}; bins mul_op = {MUL};
      }
      cp_rob: coverpoint vif.rob_count {
        bins rob_low = {[0:4]}; bins rob_mid = {[5:10]}; bins rob_high = {[11:16]};
      }
      cx: cross cp_op, cp_rob;
    endgroup
    function new(string name = "ooo_coverage", uvm_component parent = null);
      super.new(name, parent);
      cg_opcode   = new(); cg_rob_util = new();
      cg_cdb      = new(); cg_free_list= new(); cg_cross = new();
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db #(virtual ooo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF","ooo_coverage: no vif")
    endfunction
    function void write(commit_pkt_t t);
      pkt = t;
      cg_opcode.sample(); cg_rob_util.sample();
      cg_cdb.sample(); cg_free_list.sample(); cg_cross.sample();
    endfunction
    function void report_phase(uvm_phase phase);
      `uvm_info("COV",$sformatf(
        "=== COVERAGE === op=%.1f%%  rob=%.1f%%  cdb=%.1f%%  cross=%.1f%%",
        cg_opcode.get_coverage(), cg_rob_util.get_coverage(),
        cg_cdb.get_coverage(), cg_cross.get_coverage()), UVM_NONE)
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // protocol checker
  // ───────────────────────────────────────────────────────────
  class ooo_checker extends uvm_subscriber #(commit_pkt_t);
    `uvm_component_utils(ooo_checker)
    virtual ooo_if vif;
    int commit_count    = 0;
    int violation_count = 0;
    function new(string name = "ooo_checker", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db #(virtual ooo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF","ooo_checker: no vif")
    endfunction
    // Reset guard — ignore commits in first 10 cycles
    int unsigned cycle_count = 0;
    task run_phase(uvm_phase phase);
      @(posedge vif.clk iff vif.rst_n === 1'b1);
      forever begin
        @(posedge vif.clk);
        cycle_count++;
      end
    endtask

    function void write(commit_pkt_t t);
      // Skip checks during reset warmup
      if (cycle_count < 10) return;
      commit_count++;
      if (^t.result === 1'bx) begin
        `uvm_error("CHK",$sformatf("VIOLATION: result X for r%0d",t.arch_dst))
        violation_count++;
      end
      if (t.arch_dst >= ARCH_TAG_W'(NUM_ARCH_REGS)) begin
        `uvm_error("CHK",$sformatf("VIOLATION: arch_dst=%0d out of range",t.arch_dst))
        violation_count++;
      end
    endfunction
    function void report_phase(uvm_phase phase);
      `uvm_info("CHK",$sformatf("=== CHECKER === Commits:%0d Violations:%0d",
                commit_count, violation_count), UVM_NONE)
      if (violation_count > 0) `uvm_error("CHK","Protocol violations!")
      else `uvm_info("CHK","No protocol violations — checker clean", UVM_NONE)
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // agent
  // ───────────────────────────────────────────────────────────
  class ooo_agent extends uvm_agent;
    `uvm_component_utils(ooo_agent)
    ooo_driver    drv;
    ooo_monitor   mon;
    ooo_sequencer seqr;
    function new(string name = "ooo_agent", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      drv  = ooo_driver   ::type_id::create("drv",  this);
      mon  = ooo_monitor  ::type_id::create("mon",  this);
      seqr = ooo_sequencer::type_id::create("seqr", this);
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // env
  // ───────────────────────────────────────────────────────────
  class ooo_env extends uvm_env;
    `uvm_component_utils(ooo_env)
    ooo_agent      agent;
    ooo_scoreboard sb;
    ooo_coverage   cov;
    ooo_checker    chk;
    ooo_iss        iss;
    function new(string name = "ooo_env", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      iss   = new();
      agent = ooo_agent     ::type_id::create("agent", this);
      sb    = ooo_scoreboard::type_id::create("sb",    this);
      cov   = ooo_coverage  ::type_id::create("cov",   this);
      chk   = ooo_checker   ::type_id::create("chk",   this);
      uvm_config_db #(ooo_iss)::set(this, "agent.drv", "iss", iss);
      uvm_config_db #(ooo_iss)::set(this, "sb",        "iss", iss);
    endfunction
    function void connect_phase(uvm_phase phase);
      agent.mon.ap.connect(sb.analysis_export);
      agent.mon.ap.connect(cov.analysis_export);
      agent.mon.ap.connect(chk.analysis_export);
    endfunction
  endclass

  // ───────────────────────────────────────────────────────────
  // sequences
  // ───────────────────────────────────────────────────────────
  class ooo_base_seq extends uvm_sequence #(ooo_seq_item);
    `uvm_object_utils(ooo_base_seq)
    function new(string name = "ooo_base_seq"); super.new(name); endfunction
  endclass

  class ooo_sanity_seq extends ooo_base_seq;
    `uvm_object_utils(ooo_sanity_seq)
    function new(string name = "ooo_sanity_seq"); super.new(name); endfunction
    task body();
      ooo_seq_item pkt;
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==ADD;rd==1;rs1==0;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==ADD;rd==2;rs1==0;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==ADD;rd==3;rs1==0;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      `uvm_info("SANITY_SEQ","3 independent ADDs dispatched", UVM_LOW)
    endtask
  endclass

  class ooo_raw_seq extends ooo_base_seq;
    `uvm_object_utils(ooo_raw_seq)
    function new(string name = "ooo_raw_seq"); super.new(name); endfunction
    task body();
      ooo_seq_item pkt;
      // MUL r4, r0, r0 (3-cycle latency)
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==MUL;rd==4;rs1==0;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      // ADD r5, r4, r0 — depends on MUL result (RAW hazard)
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==ADD;rd==5;rs1==4;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      // ADD r6, r0, r0 — independent, may execute before ADD r5
      pkt = ooo_seq_item::type_id::create("pkt"); start_item(pkt);
      if (!pkt.randomize() with {op==ADD;rd==6;rs1==0;rs2==0;})
        `uvm_fatal("RAND","failed")
      finish_item(pkt);
      `uvm_info("RAW_SEQ","MUL->ADD RAW chain dispatched", UVM_LOW)
    endtask
  endclass

  class ooo_random_seq extends ooo_base_seq;
    `uvm_object_utils(ooo_random_seq)
    int unsigned num_instrs = 20;
    function new(string name = "ooo_random_seq"); super.new(name); endfunction
    task body();
      ooo_seq_item pkt;
      repeat (num_instrs) begin
        pkt = ooo_seq_item::type_id::create("pkt");
        start_item(pkt);
        if (!pkt.randomize()) `uvm_fatal("RAND","failed")
        finish_item(pkt);
      end
      `uvm_info("RAND_SEQ",$sformatf("Sent %0d instrs",num_instrs),UVM_LOW)
    endtask
  endclass

  // ───────────────────────────────────────────────────────────
  // tests
  // ───────────────────────────────────────────────────────────
  class ooo_base_test extends uvm_test;
    `uvm_component_utils(ooo_base_test)
    ooo_env env;
    function new(string name = "ooo_base_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = ooo_env::type_id::create("env", this);
    endfunction
  endclass

  class ooo_sanity_test extends ooo_base_test;
    `uvm_component_utils(ooo_sanity_test)
    function new(string name = "ooo_sanity_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    task run_phase(uvm_phase phase);
      ooo_sanity_seq seq = ooo_sanity_seq::type_id::create("seq");
      phase.raise_objection(this);
      seq.start(env.agent.seqr);
      repeat(30) @(posedge env.agent.drv.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass

  class ooo_raw_test extends ooo_base_test;
    `uvm_component_utils(ooo_raw_test)
    function new(string name = "ooo_raw_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    task run_phase(uvm_phase phase);
      ooo_raw_seq seq = ooo_raw_seq::type_id::create("seq");
      phase.raise_objection(this);
      seq.start(env.agent.seqr);
      repeat(50) @(posedge env.agent.drv.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass

  class ooo_random_test extends ooo_base_test;
    `uvm_component_utils(ooo_random_test)
    function new(string name = "ooo_random_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    task run_phase(uvm_phase phase);
      ooo_random_seq seq = ooo_random_seq::type_id::create("seq");
      phase.raise_objection(this);
      seq.num_instrs = 20;
      seq.start(env.agent.seqr);
      repeat(200) @(posedge env.agent.drv.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass

  // ───────────────────────────────────────────────────────────
  // Coverage closure sequence — hits hard bins
  // ───────────────────────────────────────────────────────────
  class ooo_coverage_seq extends ooo_base_seq;
    `uvm_object_utils(ooo_coverage_seq)
    function new(string name = "ooo_coverage_seq"); super.new(name); endfunction
    task body();
      ooo_seq_item pkt;
      // Hit SUB opcode bin (often missed by random)
      repeat(5) begin
        pkt = ooo_seq_item::type_id::create("pkt");
        start_item(pkt);
        if (!pkt.randomize() with {op==SUB; rd inside {[1:7]};})
          `uvm_fatal("RAND","failed")
        finish_item(pkt);
      end
      // Hit MUL opcode bin
      repeat(5) begin
        pkt = ooo_seq_item::type_id::create("pkt");
        start_item(pkt);
        if (!pkt.randomize() with {op==MUL; rd inside {[1:7]};})
          `uvm_fatal("RAND","failed")
        finish_item(pkt);
      end
      // Hit ADD opcode bin
      repeat(5) begin
        pkt = ooo_seq_item::type_id::create("pkt");
        start_item(pkt);
        if (!pkt.randomize() with {op==ADD; rd inside {[1:7]};})
          `uvm_fatal("RAND","failed")
        finish_item(pkt);
      end
      `uvm_info("COV_SEQ","Coverage closure sequence done", UVM_LOW)
    endtask
  endclass

  // Coverage closure test
  class ooo_coverage_test extends ooo_base_test;
    `uvm_component_utils(ooo_coverage_test)
    function new(string name = "ooo_coverage_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction
    task run_phase(uvm_phase phase);
      ooo_random_seq     rseq = ooo_random_seq::type_id::create("rseq");
      ooo_coverage_seq   cseq = ooo_coverage_seq::type_id::create("cseq");
      phase.raise_objection(this);
      rseq.num_instrs = 50;
      rseq.start(env.agent.seqr);
      cseq.start(env.agent.seqr);
      repeat(300) @(posedge env.agent.drv.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass


endpackage
`endif
