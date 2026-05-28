import ooo_pkg::*;

// Physical register file — 32 x 32-bit
// Written when CDB broadcasts a result.
// Read by reservation station at dispatch time.
module phys_reg_file (
  input  logic                     clk,
  input  logic                     rst_n,

  // CDB write port
  input  cdb_t                     cdb,

  // Read ports (two sources per instruction at dispatch)
  input  logic [PHYS_TAG_W-1:0]    rd_addr0,
  input  logic [PHYS_TAG_W-1:0]    rd_addr1,
  output logic [DATA_WIDTH-1:0]    rd_data0,
  output logic [DATA_WIDTH-1:0]    rd_data1,

  // Valid bits — which physical regs have a committed value
  output logic [NUM_PHYS_REGS-1:0] preg_valid
);

  logic [DATA_WIDTH-1:0]   regs  [0:NUM_PHYS_REGS-1];
  logic [NUM_PHYS_REGS-1:0] valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < NUM_PHYS_REGS; i++)
        regs[i] <= '0;
      // p0–p7 valid at reset (mapped to r0–r7, all zero)
      valid <= 32'h0000_00FF;
    end else if (cdb.valid) begin
      regs[cdb.tag]  <= cdb.data;
      valid[cdb.tag] <= 1'b1;
    end
  end

  assign rd_data0  = regs[rd_addr0];
  assign rd_data1  = regs[rd_addr1];
  assign preg_valid = valid;

endmodule
