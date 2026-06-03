import ooo_pkg::*;

module ooo_sva (
  input logic        clk,
  input logic        rst_n,
  input logic        fetch_valid,
  input logic        fetch_stall,
  input logic        rob_full,
  input logic        rob_empty,
  input logic        rs_full,
  input logic        rs_empty,
  input logic        cdb_conflict,
  input logic [4:0]  rob_count,
  input logic [5:0]  free_count,
  input commit_pkt_t commit,
  input cdb_t        cdb_out
);

  // 1: No dispatch when ROB full
  property p_no_dispatch_rob_full;
    @(posedge clk) disable iff (!rst_n)
    rob_full |-> fetch_stall;
  endproperty
  a_no_dispatch_rob_full: assert property (p_no_dispatch_rob_full)
    else $error("SVA FAIL: dispatch allowed when ROB full");

  // 2: No dispatch when RS full
  property p_no_dispatch_rs_full;
    @(posedge clk) disable iff (!rst_n)
    rs_full |-> fetch_stall;
  endproperty
  a_no_dispatch_rs_full: assert property (p_no_dispatch_rs_full)
    else $error("SVA FAIL: dispatch allowed when RS full");

  // 3: ROB count never exceeds depth
  property p_rob_count_max;
    @(posedge clk) disable iff (!rst_n)
    rob_count <= ROB_DEPTH;
  endproperty
  a_rob_count_max: assert property (p_rob_count_max)
    else $error("SVA FAIL: ROB count exceeded ROB_DEPTH");

  // 4: Free count never exceeds phys reg count
  property p_free_count_max;
    @(posedge clk) disable iff (!rst_n)
    free_count <= NUM_PHYS_REGS;
  endproperty
  a_free_count_max: assert property (p_free_count_max)
    else $error("SVA FAIL: free_count exceeded NUM_PHYS_REGS");

  // 5: Commit valid only when ROB not empty
  property p_commit_needs_rob;
    @(posedge clk) disable iff (!rst_n)
    commit.valid |-> !rob_empty;
  endproperty
  a_commit_needs_rob: assert property (p_commit_needs_rob)
    else $error("SVA FAIL: commit asserted when ROB empty");

  // 6: CDB tag must be valid phys reg
  property p_cdb_tag_valid;
    @(posedge clk) disable iff (!rst_n)
    cdb_out.valid |-> (cdb_out.tag < NUM_PHYS_REGS);
  endproperty
  a_cdb_tag_valid: assert property (p_cdb_tag_valid)
    else $error("SVA FAIL: CDB tag out of range");

  // 7: Commit arch_dst must be valid register
  property p_commit_arch_dst_valid;
    @(posedge clk) disable iff (!rst_n)
    commit.valid |-> (commit.arch_dst < NUM_ARCH_REGS);
  endproperty
  a_commit_arch_dst_valid: assert property (p_commit_arch_dst_valid)
    else $error("SVA FAIL: commit arch_dst out of range");

  // 8: Stall asserted when ROB full and fetch valid
  property p_stall_persistent;
    @(posedge clk) disable iff (!rst_n)
    (rob_full && fetch_valid) |-> fetch_stall;
  endproperty
  a_stall_persistent: assert property (p_stall_persistent)
    else $error("SVA FAIL: stall not asserted during ROB full + fetch");

  // 9: After reset ROB is empty
  property p_reset_rob_empty;
    @(posedge clk)
    $rose(rst_n) |=> rob_empty;
  endproperty
  a_reset_rob_empty: assert property (p_reset_rob_empty)
    else $error("SVA FAIL: ROB not empty after reset");

  // 10: After reset RS is empty
  property p_reset_rs_empty;
    @(posedge clk)
    $rose(rst_n) |=> rs_empty;
  endproperty
  a_reset_rs_empty: assert property (p_reset_rs_empty)
    else $error("SVA FAIL: RS not empty after reset");

  // 11: rob_empty consistent with rob_count
  property p_rob_empty_consistent;
    @(posedge clk) disable iff (!rst_n)
    rob_empty |-> (rob_count == 0);
  endproperty
  a_rob_empty_consistent: assert property (p_rob_empty_consistent)
    else $error("SVA FAIL: rob_empty asserted but rob_count != 0");

  // 12: rs_empty and rs_full never both asserted
  property p_rs_empty_consistent;
    @(posedge clk) disable iff (!rst_n)
    rs_empty |-> !rs_full;
  endproperty
  a_rs_empty_consistent: assert property (p_rs_empty_consistent)
    else $error("SVA FAIL: rs_empty and rs_full both asserted");

  // Cover properties
  c_rob_full:     cover property (@(posedge clk) disable iff (!rst_n) rob_full);
  c_cdb_conflict: cover property (@(posedge clk) disable iff (!rst_n) cdb_conflict);
  c_commit_seen:  cover property (@(posedge clk) disable iff (!rst_n) commit.valid);

endmodule
