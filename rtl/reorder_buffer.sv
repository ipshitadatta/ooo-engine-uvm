import ooo_pkg::*;

// 16-entry Reorder Buffer — circular queue
// Instructions enter at tail (dispatch), leave at head (commit).
// Execution units write results to their assigned ROB slot.
// Head commits only when its ready bit is set — guarantees in-order commit.
module reorder_buffer (
  input  logic       clk,
  input  logic       rst_n,

  // Dispatch: allocate ROB entry at tail
  input  logic                    dispatch_valid,
  input  opcode_e                 dispatch_op,
  input  logic [ARCH_TAG_W-1:0]   dispatch_arch_dst,
  input  logic [PHYS_TAG_W-1:0]   dispatch_phys_dst,
  input  logic [PHYS_TAG_W-1:0]   dispatch_old_phys,
  output logic [ROB_TAG_W-1:0]    dispatch_rob_tag,  // assigned ROB slot
  output logic                    rob_full,
  output logic                    rob_empty,

  // Writeback: execution unit completed — write result to ROB slot
  input  cdb_t                    cdb,

  // Commit: head entry commits to arch reg file
  output commit_pkt_t             commit,

  // Debug: how many entries in flight
  output logic [4:0]              rob_count
);

  rob_entry_t entries [0:ROB_DEPTH-1];
  logic [ROB_TAG_W-1:0] head, tail;
  logic [4:0]           count;

  assign dispatch_rob_tag = tail;
  assign rob_full         = (count == ROB_DEPTH);
  assign rob_empty        = (count == 0);
  assign rob_count        = count;

  // ─── Commit logic ─────────────────────────────────────────
  always_comb begin
    commit        = '0;
    commit.valid  = 1'b0;
    if (!rob_empty && entries[head].valid && entries[head].ready) begin
      commit.valid     = 1'b1;
      commit.op        = entries[head].op;
      commit.arch_dst  = entries[head].arch_dst;
      commit.phys_dst  = entries[head].phys_dst;
      commit.old_phys  = entries[head].old_phys;
      commit.result    = entries[head].result;
    end
  end

  // ─── Sequential update ────────────────────────────────────
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      head  <= '0;
      tail  <= '0;
      count <= '0;
      for (int i = 0; i < ROB_DEPTH; i++) begin
        entries[i]       <= '0;
        entries[i].valid <= 1'b0;
        entries[i].ready <= 1'b0;
      end
    end else begin

      // CDB writeback — mark entry ready, store result
      if (cdb.valid) begin
        for (int i = 0; i < ROB_DEPTH; i++) begin
          if (entries[i].valid && !entries[i].ready &&
              entries[i].phys_dst == cdb.tag) begin
            entries[i].ready  <= 1'b1;
            entries[i].result <= cdb.data;
          end
        end
      end

      // Commit — head entry graduates
      if (commit.valid) begin
        entries[head].valid <= 1'b0;
        entries[head].ready <= 1'b0;
        head  <= ROB_TAG_W'(head + 1);
        count <= count - 1;
      end

      // Dispatch — allocate tail entry
      if (dispatch_valid && !rob_full) begin
        entries[tail].valid    <= 1'b1;
        entries[tail].ready    <= 1'b0;
        entries[tail].op       <= dispatch_op;
        entries[tail].arch_dst <= dispatch_arch_dst;
        entries[tail].phys_dst <= dispatch_phys_dst;
        entries[tail].old_phys <= dispatch_old_phys;
        entries[tail].result   <= '0;
        tail  <= ROB_TAG_W'(tail + 1);
        count <= count + (commit.valid ? 0 : 1);
      end else if (commit.valid && !dispatch_valid) begin
        // count already decremented above
      end

    end
  end

endmodule
