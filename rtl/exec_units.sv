import ooo_pkg::*;

// Two execution units: ALU (1-cycle) and MUL/MEM (3-cycle / 2-cycle)
// Both write results to CDB when done.
module exec_units (
  input  logic      clk,
  input  logic      rst_n,

  // Issue from RS — two independent ports
  input  logic                    alu_valid,
  input  opcode_e                 alu_op,
  input  logic [DATA_WIDTH-1:0]   alu_vj,
  input  logic [DATA_WIDTH-1:0]   alu_vk,
  input  logic [ROB_TAG_W-1:0]    alu_rob_tag,
  input  logic [PHYS_TAG_W-1:0]   alu_phys_dst,

  input  logic                    mul_valid,
  input  opcode_e                 mul_op,
  input  logic [DATA_WIDTH-1:0]   mul_vj,
  input  logic [DATA_WIDTH-1:0]   mul_vk,
  input  logic [ROB_TAG_W-1:0]    mul_rob_tag,
  input  logic [PHYS_TAG_W-1:0]   mul_phys_dst,
  input  logic [15:0]             mul_imm,

  // CDB outputs — one per unit
  output cdb_t                    alu_cdb,
  output cdb_t                    mul_cdb
);

  // ─── ALU unit — 1 cycle ───────────────────────────────────
  logic [DATA_WIDTH-1:0] alu_result;

  always_comb begin
    case (alu_op)
      ADD:     alu_result = alu_vj + alu_vk;
      SUB:     alu_result = alu_vj - alu_vk;
      default: alu_result = alu_vj + alu_vk;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      alu_cdb <= '0;
    end else begin
      alu_cdb.valid  <= alu_valid;
      alu_cdb.tag    <= alu_phys_dst;
      alu_cdb.data   <= alu_result;
      alu_cdb.rob_id <= alu_rob_tag;
    end
  end

  // ─── MUL unit — 3 cycle pipeline ─────────────────────────
  // Stage registers
  logic                  mul_s1_valid, mul_s2_valid;
  logic [DATA_WIDTH-1:0] mul_s1_result, mul_s2_result;
  logic [ROB_TAG_W-1:0]  mul_s1_rob, mul_s2_rob;
  logic [PHYS_TAG_W-1:0] mul_s1_dst,  mul_s2_dst;

  logic [DATA_WIDTH-1:0] mul_raw_result;
  assign mul_raw_result = (mul_op == MUL) ? (mul_vj * mul_vk)
                        : (mul_op == LD)  ? (mul_vj + {{16{mul_imm[15]}}, mul_imm})
                        :                   (mul_vj + {{16{mul_imm[15]}}, mul_imm});

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mul_s1_valid <= 0; mul_s2_valid <= 0; mul_cdb <= '0;
      mul_s1_result<= 0; mul_s2_result<= 0;
      mul_s1_rob   <= 0; mul_s2_rob   <= 0;
      mul_s1_dst   <= 0; mul_s2_dst   <= 0;
    end else begin
      // Stage 1
      mul_s1_valid  <= mul_valid;
      mul_s1_result <= mul_raw_result;
      mul_s1_rob    <= mul_rob_tag;
      mul_s1_dst    <= mul_phys_dst;
      // Stage 2
      mul_s2_valid  <= mul_s1_valid;
      mul_s2_result <= mul_s1_result;
      mul_s2_rob    <= mul_s1_rob;
      mul_s2_dst    <= mul_s1_dst;
      // Stage 3 → CDB
      mul_cdb.valid  <= mul_s2_valid;
      mul_cdb.data   <= mul_s2_result;
      mul_cdb.rob_id <= mul_s2_rob;
      mul_cdb.tag    <= mul_s2_dst;
    end
  end

endmodule
