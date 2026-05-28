import ooo_pkg::*;

// Top-level OoO engine
// Wires: fetch → rename → dispatch → RS → exec → CDB → ROB → commit
module ooo_top (
  input  logic        clk,
  input  logic        rst_n,

  // Instruction fetch interface
  input  logic        fetch_valid,
  input  instr_t      fetch_instr,
  output logic        fetch_stall,   // back-pressure to fetch

  // Commit output (for UVM monitor)
  output commit_pkt_t commit,

  // Status signals (for SVA and coverage)
  output logic        rob_full,
  output logic        rob_empty,
  output logic        rs_full,
  output logic        rs_empty,
  output logic        cdb_conflict,
  output logic [4:0]  rob_count,
  output logic [5:0]  free_count,
  output cdb_t        cdb_out
);

  // ─── Internal wires ───────────────────────────────────────
  // Rename outputs
  logic [PHYS_TAG_W-1:0] phys_rd, phys_rs1, phys_rs2, old_phys_rd;
  logic                  rename_ok;

  // Phys reg file read
  logic [DATA_WIDTH-1:0] prf_val_rs1, prf_val_rs2;
  logic [NUM_PHYS_REGS-1:0] preg_valid;

  // RS1 ready flags
  logic rs1_ready, rs2_ready;

  // ROB allocation
  logic [ROB_TAG_W-1:0]  rob_tag;

  // Dispatch gate
  logic dispatch_valid;
  logic has_dst;

  // Issue from RS
  logic                   issue_valid;
  opcode_e                issue_op;
  logic [DATA_WIDTH-1:0]  issue_vj, issue_vk;
  logic [ROB_TAG_W-1:0]   issue_rob_tag;
  logic [PHYS_TAG_W-1:0]  issue_phys_dst;
  logic [15:0]            issue_imm;

  // Exec unit CDB outputs
  cdb_t alu_cdb, mul_cdb;

  // Issue routing — ALU vs MUL/MEM
  logic alu_issue, mul_issue;
  assign alu_issue = issue_valid && (issue_op == ADD || issue_op == SUB);
  assign mul_issue = issue_valid && (issue_op == MUL || issue_op == LD || issue_op == ST);

  // Dispatch gating — stall if ROB full, RS full, or no free phys reg
  assign has_dst       = (fetch_instr.op != ST);
  assign dispatch_valid= fetch_valid && !rob_full && !rs_full && rename_ok;
  assign fetch_stall   = rob_full || rs_full || !rename_ok;

  // RS1/RS2 ready: is the physical register already valid?
  assign rs1_ready = preg_valid[phys_rs1];
  assign rs2_ready = preg_valid[phys_rs2] || !has_dst;

  // ─── Dispatch age counter ─────────────────────────────────
  logic [3:0] age_ctr;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) age_ctr <= '0;
    else if (dispatch_valid) age_ctr <= age_ctr + 1;

  // ─── Module instantiations ────────────────────────────────
  rename_table u_rename (
    .clk              (clk),
    .rst_n            (rst_n),
    .dispatch_valid   (dispatch_valid),
    .dispatch_rd      (fetch_instr.rd),
    .dispatch_rs1     (fetch_instr.rs1),
    .dispatch_rs2     (fetch_instr.rs2),
    .dispatch_has_dst (has_dst),
    .phys_rd          (phys_rd),
    .phys_rs1         (phys_rs1),
    .phys_rs2         (phys_rs2),
    .old_phys_rd      (old_phys_rd),
    .rename_ok        (rename_ok),
    .commit_valid     (commit.valid),
    .commit_old_phys  (commit.old_phys),
    .free_count       (free_count)
  );

  phys_reg_file u_prf (
    .clk        (clk),
    .rst_n      (rst_n),
    .cdb        (cdb_out),
    .rd_addr0   (phys_rs1),
    .rd_addr1   (phys_rs2),
    .rd_data0   (prf_val_rs1),
    .rd_data1   (prf_val_rs2),
    .preg_valid (preg_valid)
  );

  reservation_station u_rs (
    .clk                (clk),
    .rst_n              (rst_n),
    .dispatch_valid     (dispatch_valid),
    .dispatch_op        (fetch_instr.op),
    .dispatch_phys_rs1  (phys_rs1),
    .dispatch_phys_rs2  (phys_rs2),
    .dispatch_val_rs1   (prf_val_rs1),
    .dispatch_val_rs2   (prf_val_rs2),
    .dispatch_rs1_ready (rs1_ready),
    .dispatch_rs2_ready (rs2_ready),
    .dispatch_rob_tag   (rob_tag),
    .dispatch_phys_dst  (phys_rd),
    .dispatch_imm       (fetch_instr.imm),
    .dispatch_age       (age_ctr),
    .cdb                (cdb_out),
    .issue_valid        (issue_valid),
    .issue_op           (issue_op),
    .issue_vj           (issue_vj),
    .issue_vk           (issue_vk),
    .issue_rob_tag      (issue_rob_tag),
    .issue_phys_dst     (issue_phys_dst),
    .issue_imm          (issue_imm),
    .rs_full            (rs_full),
    .rs_empty           (rs_empty)
  );

  reorder_buffer u_rob (
    .clk                (clk),
    .rst_n              (rst_n),
    .dispatch_valid     (dispatch_valid),
    .dispatch_op        (fetch_instr.op),
    .dispatch_arch_dst  (fetch_instr.rd),
    .dispatch_phys_dst  (phys_rd),
    .dispatch_old_phys  (old_phys_rd),
    .dispatch_rob_tag   (rob_tag),
    .rob_full           (rob_full),
    .rob_empty          (rob_empty),
    .cdb                (cdb_out),
    .commit             (commit),
    .rob_count          (rob_count)
  );

  exec_units u_exec (
    .clk          (clk),
    .rst_n        (rst_n),
    .alu_valid    (alu_issue),
    .alu_op       (issue_op),
    .alu_vj       (issue_vj),
    .alu_vk       (issue_vk),
    .alu_rob_tag  (issue_rob_tag),
    .alu_phys_dst (issue_phys_dst),
    .mul_valid    (mul_issue),
    .mul_op       (issue_op),
    .mul_vj       (issue_vj),
    .mul_vk       (issue_vk),
    .mul_rob_tag  (issue_rob_tag),
    .mul_phys_dst (issue_phys_dst),
    .mul_imm      (issue_imm),
    .alu_cdb      (alu_cdb),
    .mul_cdb      (mul_cdb)
  );

  cdb u_cdb (
    .clk          (clk),
    .rst_n        (rst_n),
    .alu_cdb      (alu_cdb),
    .mul_cdb      (mul_cdb),
    .cdb_out      (cdb_out),
    .cdb_conflict (cdb_conflict)
  );

  arch_reg_file u_arf (
    .clk      (clk),
    .rst_n    (rst_n),
    .commit   (commit),
    .rd_addr0 ('0),
    .rd_addr1 ('0),
    .rd_data0 (),
    .rd_data1 ()
  );

endmodule
