import ooo_pkg::*;

interface ooo_if (input logic clk);
  logic        rst_n;

  // Fetch interface — TB drives instructions in
  logic        fetch_valid;
  instr_t      fetch_instr;
  logic        fetch_stall;   // DUT back-pressure

  // Commit interface — TB monitors committed results
  commit_pkt_t commit;

  // Status signals for SVA and coverage
  logic        rob_full;
  logic        rob_empty;
  logic        rs_full;
  logic        rs_empty;
  logic        cdb_conflict;
  logic [4:0]  rob_count;
  logic [5:0]  free_count;
  cdb_t        cdb_out;
endinterface
