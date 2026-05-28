import ooo_pkg::*;

// Common Data Bus — arbitrates between ALU and MUL results
// ALU gets priority. MUL result is held if ALU also completes same cycle.
module cdb (
  input  logic  clk,
  input  logic  rst_n,

  input  cdb_t  alu_cdb,
  input  cdb_t  mul_cdb,

  output cdb_t  cdb_out,       // winner — broadcast to RS and ROB
  output logic  cdb_conflict   // both wanted CDB same cycle (coverage bin)
);

  assign cdb_conflict = alu_cdb.valid && mul_cdb.valid;

  // ALU wins on conflict
  always_comb begin
    if (alu_cdb.valid)
      cdb_out = alu_cdb;
    else if (mul_cdb.valid)
      cdb_out = mul_cdb;
    else
      cdb_out = '0;
  end

endmodule
