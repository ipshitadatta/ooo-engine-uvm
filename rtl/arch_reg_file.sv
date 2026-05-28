import ooo_pkg::*;

// Architectural register file — 8 x 32-bit
// Written ONLY on ROB commit. Never written by execution units directly.
// This is what the programmer sees.
module arch_reg_file (
  input  logic                    clk,
  input  logic                    rst_n,

  // Commit write port (from ROB head)
  input  commit_pkt_t             commit,

  // Read ports (for ISS/debug — not on the OoO critical path)
  input  logic [ARCH_TAG_W-1:0]   rd_addr0,
  input  logic [ARCH_TAG_W-1:0]   rd_addr1,
  output logic [DATA_WIDTH-1:0]   rd_data0,
  output logic [DATA_WIDTH-1:0]   rd_data1
);

  logic [DATA_WIDTH-1:0] regs [0:NUM_ARCH_REGS-1];

  // Write on commit
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < NUM_ARCH_REGS; i++)
        regs[i] <= '0;
    end else if (commit.valid && commit.op != ST) begin
      regs[commit.arch_dst] <= commit.result;
    end
  end

  // Combinational reads
  assign rd_data0 = regs[rd_addr0];
  assign rd_data1 = regs[rd_addr1];

endmodule
