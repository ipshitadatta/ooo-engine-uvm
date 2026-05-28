import ooo_pkg::*;

// 8-entry Reservation Station
// Holds instructions waiting for their operands.
// Snoops the CDB every cycle to capture results.
// Issues oldest ready instruction to execution units.
module reservation_station (
  input  logic      clk,
  input  logic      rst_n,

  // Dispatch port — new instruction enters RS
  input  logic                    dispatch_valid,
  input  opcode_e                 dispatch_op,
  input  logic [PHYS_TAG_W-1:0]   dispatch_phys_rs1,
  input  logic [PHYS_TAG_W-1:0]   dispatch_phys_rs2,
  input  logic [DATA_WIDTH-1:0]   dispatch_val_rs1,   // value if already ready
  input  logic [DATA_WIDTH-1:0]   dispatch_val_rs2,
  input  logic                    dispatch_rs1_ready, // is rs1 already in phys reg?
  input  logic                    dispatch_rs2_ready,
  input  logic [ROB_TAG_W-1:0]    dispatch_rob_tag,
  input  logic [PHYS_TAG_W-1:0]   dispatch_phys_dst,
  input  logic [15:0]             dispatch_imm,
  input  logic [3:0]              dispatch_age,

  // CDB broadcast — capture matching results
  input  cdb_t                    cdb,

  // Issue port — send ready instruction to execution unit
  output logic                    issue_valid,
  output opcode_e                 issue_op,
  output logic [DATA_WIDTH-1:0]   issue_vj,
  output logic [DATA_WIDTH-1:0]   issue_vk,
  output logic [ROB_TAG_W-1:0]    issue_rob_tag,
  output logic [PHYS_TAG_W-1:0]   issue_phys_dst,
  output logic [15:0]             issue_imm,

  // Status
  output logic                    rs_full,
  output logic                    rs_empty
);

  rs_entry_t entries [0:RS_DEPTH-1];

  // ─── CDB capture — update Vj/Vk for waiting entries ──────
  // This runs combinationally so issued values are always fresh
  rs_entry_t entries_after_cdb [0:RS_DEPTH-1];

  always_comb begin
    for (int i = 0; i < RS_DEPTH; i++) begin
      entries_after_cdb[i] = entries[i];
      if (entries[i].busy && cdb.valid) begin
        // If waiting for this tag on rs1 — capture value
        if (!entries[i].qj_ready && entries[i].qj == cdb.tag) begin
          entries_after_cdb[i].vj       = cdb.data;
          entries_after_cdb[i].qj_ready = 1'b1;
        end
        // If waiting for this tag on rs2 — capture value
        if (!entries[i].qk_ready && entries[i].qk == cdb.tag) begin
          entries_after_cdb[i].vk       = cdb.data;
          entries_after_cdb[i].qk_ready = 1'b1;
        end
      end
    end
  end

  // ─── Issue select — oldest ready entry ───────────────────
  logic [RS_DEPTH-1:0] ready_mask;
  logic                any_ready;
  logic [2:0]          issue_idx;

  always_comb begin
    for (int i = 0; i < RS_DEPTH; i++)
      ready_mask[i] = entries_after_cdb[i].busy
                    && entries_after_cdb[i].qj_ready
                    && entries_after_cdb[i].qk_ready;
    any_ready = |ready_mask;

    // Select oldest (highest age value) among ready entries
    issue_idx = '0;
    for (int i = 0; i < RS_DEPTH; i++) begin
      if (ready_mask[i]) begin
        if (!ready_mask[issue_idx] ||
            entries_after_cdb[i].age > entries_after_cdb[issue_idx].age)
          issue_idx = 3'(i);
      end
    end
  end

  assign issue_valid    = any_ready;
  assign issue_op       = entries_after_cdb[issue_idx].op;
  assign issue_vj       = entries_after_cdb[issue_idx].vj;
  assign issue_vk       = entries_after_cdb[issue_idx].vk;
  assign issue_rob_tag  = entries_after_cdb[issue_idx].rob_tag;
  assign issue_phys_dst = entries_after_cdb[issue_idx].phys_dst;
  assign issue_imm      = entries_after_cdb[issue_idx].imm;

  // ─── Find free RS slot ────────────────────────────────────
  logic [2:0] free_idx;
  logic       any_free;

  always_comb begin
    free_idx = '0;
    any_free = 1'b0;
    for (int i = RS_DEPTH-1; i >= 0; i--) begin
      if (!entries[i].busy) begin
        free_idx = 3'(i);
        any_free = 1'b1;
      end
    end
  end

  // ─── RS full/empty ────────────────────────────────────────
  logic [RS_DEPTH-1:0] busy_mask;
  always_comb begin
    for (int i = 0; i < RS_DEPTH; i++)
      busy_mask[i] = entries[i].busy;
  end
  assign rs_full  = &busy_mask;
  assign rs_empty = ~|busy_mask;

  // ─── Update entries ───────────────────────────────────────
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < RS_DEPTH; i++) begin
        entries[i]        <= '0;
        entries[i].busy   <= 1'b0;
      end
    end else begin
      // Latch CDB captures
      for (int i = 0; i < RS_DEPTH; i++)
        entries[i] <= entries_after_cdb[i];

      // Issue: clear issued entry
      if (any_ready)
        entries[issue_idx].busy <= 1'b0;

      // Dispatch: fill free slot
      if (dispatch_valid && any_free) begin
        entries[free_idx].busy      <= 1'b1;
        entries[free_idx].op        <= dispatch_op;
        entries[free_idx].vj        <= dispatch_val_rs1;
        entries[free_idx].vk        <= dispatch_val_rs2;
        entries[free_idx].qj        <= dispatch_phys_rs1;
        entries[free_idx].qk        <= dispatch_phys_rs2;
        entries[free_idx].qj_ready  <= dispatch_rs1_ready;
        entries[free_idx].qk_ready  <= dispatch_rs2_ready;
        entries[free_idx].rob_tag   <= dispatch_rob_tag;
        entries[free_idx].phys_dst  <= dispatch_phys_dst;
        entries[free_idx].imm       <= dispatch_imm;
        entries[free_idx].age       <= dispatch_age;
      end
    end
  end

endmodule
