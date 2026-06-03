import ooo_pkg::*;

module tb_formal (
  input logic clk,
  input logic rst_n,
  input logic fetch_valid,
  input instr_t fetch_instr
);

  // ─── DUT outputs ─────────────────────────────────────────
  logic        fetch_stall;
  commit_pkt_t commit;
  logic        rob_full;
  logic        rob_empty;
  logic        rs_full;
  logic        rs_empty;
  logic        cdb_conflict;
  logic [4:0]  rob_count;
  logic [5:0]  free_count;
  cdb_t        cdb_out;

  // ─── DUT ──────────────────────────────────────────────────
  ooo_top u_dut (
    .clk         (clk),
    .rst_n       (rst_n),
    .fetch_valid (fetch_valid),
    .fetch_instr (fetch_instr),
    .fetch_stall (fetch_stall),
    .commit      (commit),
    .rob_full    (rob_full),
    .rob_empty   (rob_empty),
    .rs_full     (rs_full),
    .rs_empty    (rs_empty),
    .cdb_conflict(cdb_conflict),
    .rob_count   (rob_count),
    .free_count  (free_count),
    .cdb_out     (cdb_out)
  );

  // ─── SVA module ───────────────────────────────────────────
  ooo_sva u_sva (
    .clk         (clk),
    .rst_n       (rst_n),
    .fetch_valid (fetch_valid),
    .fetch_stall (fetch_stall),
    .rob_full    (rob_full),
    .rob_empty   (rob_empty),
    .rs_full     (rs_full),
    .rs_empty    (rs_empty),
    .cdb_conflict(cdb_conflict),
    .rob_count   (rob_count),
    .free_count  (free_count),
    .commit      (commit),
    .cdb_out     (cdb_out)
  );

  // ─── Input constraints ────────────────────────────────────
  // Only legal opcodes can be fetched
  assume property (@(posedge clk)
    fetch_valid |-> fetch_instr.op inside {ADD, SUB, MUL, LD, ST});

  // Architectural registers always in valid range
  assume property (@(posedge clk)
    fetch_valid |-> fetch_instr.rd  < NUM_ARCH_REGS);
  assume property (@(posedge clk)
    fetch_valid |-> fetch_instr.rs1 < NUM_ARCH_REGS);
  assume property (@(posedge clk)
    fetch_valid |-> fetch_instr.rs2 < NUM_ARCH_REGS);

  // Reset settling constraint: no fetch during reset or
  // the cycle reset deasserts — matches real system behavior
  // (fetch unit held inactive until pipeline is fully reset)
  assume property (@(posedge clk)
    !rst_n |-> !fetch_valid);
  assume property (@(posedge clk)
    $rose(rst_n) |-> !fetch_valid);

endmodule
