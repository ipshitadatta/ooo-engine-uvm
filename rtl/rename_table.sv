import ooo_pkg::*;

// Register Alias Table + Free List
// Maps each architectural register to a physical register.
// Allocates a new physical register on every instruction dispatch.
// Frees the old physical register on commit.
module rename_table (
  input  logic                     clk,
  input  logic                     rst_n,

  // Dispatch: rename src and dst registers
  input  logic                     dispatch_valid,
  input  logic [ARCH_TAG_W-1:0]    dispatch_rd,   // arch destination
  input  logic [ARCH_TAG_W-1:0]    dispatch_rs1,  // arch source 1
  input  logic [ARCH_TAG_W-1:0]    dispatch_rs2,  // arch source 2
  input  logic                     dispatch_has_dst, // ST has no dst

  // Renamed outputs
  output logic [PHYS_TAG_W-1:0]    phys_rd,       // new phys reg for dst
  output logic [PHYS_TAG_W-1:0]    phys_rs1,      // current mapping of rs1
  output logic [PHYS_TAG_W-1:0]    phys_rs2,      // current mapping of rs2
  output logic [PHYS_TAG_W-1:0]    old_phys_rd,   // previous mapping of rd (to free on commit)
  output logic                     rename_ok,      // free list has a register available

  // Commit: free old physical register
  input  logic                     commit_valid,
  input  logic [PHYS_TAG_W-1:0]    commit_old_phys,

  // Debug: expose free list count
  output logic [5:0]               free_count
);

  // ─── Register Alias Table ─────────────────────────────────
  // rat[i] = current physical register for architectural register i
  logic [PHYS_TAG_W-1:0] rat [0:NUM_ARCH_REGS-1];

  // ─── Free List ────────────────────────────────────────────
  // free_list[i] = 1 means physical register i is available
  // p0–p7 pre-allocated at reset (mapped to r0–r7)
  logic [NUM_PHYS_REGS-1:0] free_list;

  // ─── Find lowest free physical register ───────────────────
  logic [PHYS_TAG_W-1:0] next_free;
  logic                  any_free;

  always_comb begin
    next_free = '0;
    any_free  = 1'b0;
    for (int i = NUM_PHYS_REGS-1; i >= 0; i--) begin
      if (free_list[i]) begin
        next_free = PHYS_TAG_W'(i);
        any_free  = 1'b1;
      end
    end
  end

  assign rename_ok   = any_free;
  assign phys_rs1    = rat[dispatch_rs1];
  assign phys_rs2    = rat[dispatch_rs2];
  assign phys_rd     = next_free;
  assign old_phys_rd = rat[dispatch_rd];

  // ─── Free list population count ───────────────────────────
  always_comb begin
    free_count = '0;
    for (int i = 0; i < NUM_PHYS_REGS; i++)
      free_count = free_count + free_list[i];
  end

  // ─── Update RAT and free list ─────────────────────────────
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // p0=r0, p1=r1, ... p7=r7
      for (int i = 0; i < NUM_ARCH_REGS; i++)
        rat[i] <= PHYS_TAG_W'(i);
      // p8–p31 free, p0–p7 in use
      free_list <= FREE_LIST_INIT;
    end else begin
      // Commit: free old physical register
      if (commit_valid && commit_old_phys >= PHYS_TAG_W'(NUM_ARCH_REGS))
        free_list[commit_old_phys] <= 1'b1;

      // Dispatch: allocate new physical register for destination
      if (dispatch_valid && dispatch_has_dst && any_free) begin
        rat[dispatch_rd]       <= next_free;
        free_list[next_free]   <= 1'b0;
      end
    end
  end

endmodule
