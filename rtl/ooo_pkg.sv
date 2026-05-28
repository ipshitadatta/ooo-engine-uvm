package ooo_pkg;

  // ─── Sizing parameters ────────────────────────────────────
  parameter int NUM_ARCH_REGS  = 8;    // r0–r7 (architectural)
  parameter int NUM_PHYS_REGS  = 32;   // p0–p31 (physical rename pool)
  parameter int ROB_DEPTH      = 16;   // reorder buffer entries
  parameter int RS_DEPTH       = 8;    // reservation station entries
  parameter int DATA_WIDTH     = 32;   // operand width
  parameter int ROB_TAG_W      = $clog2(ROB_DEPTH);   // 4 bits
  parameter int PHYS_TAG_W     = $clog2(NUM_PHYS_REGS); // 5 bits
  parameter int ARCH_TAG_W     = $clog2(NUM_ARCH_REGS);  // 3 bits

  // ─── Opcodes ─────────────────────────────────────────────
  typedef enum logic [2:0] {
    ADD = 3'b000,   // rd = rs1 + rs2        (1-cycle ALU)
    SUB = 3'b001,   // rd = rs1 - rs2        (1-cycle ALU)
    MUL = 3'b010,   // rd = rs1 * rs2        (3-cycle MUL)
    LD  = 3'b011,   // rd = mem[rs1 + imm]   (2-cycle MEM)
    ST  = 3'b100    // mem[rs1 + imm] = rs2  (2-cycle MEM, no dst)
  } opcode_e;

  // ─── Instruction (from fetch/decode) ─────────────────────
  typedef struct packed {
    opcode_e            op;
    logic [ARCH_TAG_W-1:0] rd;    // architectural destination
    logic [ARCH_TAG_W-1:0] rs1;   // architectural source 1
    logic [ARCH_TAG_W-1:0] rs2;   // architectural source 2
    logic [15:0]           imm;   // immediate (LD/ST offset)
  } instr_t;

  // ─── Reservation Station entry ───────────────────────────
  typedef struct packed {
    logic                   busy;
    opcode_e                op;
    logic [DATA_WIDTH-1:0]  vj;       // value of rs1 (if ready)
    logic [DATA_WIDTH-1:0]  vk;       // value of rs2 (if ready)
    logic [PHYS_TAG_W-1:0]  qj;       // phys tag awaited for rs1 (0=ready)
    logic [PHYS_TAG_W-1:0]  qk;       // phys tag awaited for rs2 (0=ready)
    logic                   qj_ready; // vj is valid
    logic                   qk_ready; // vk is valid
    logic [ROB_TAG_W-1:0]   rob_tag;  // which ROB entry owns this
    logic [PHYS_TAG_W-1:0]  phys_dst; // physical destination register
    logic [15:0]            imm;
    logic [3:0]             age;      // dispatch order for priority
  } rs_entry_t;

  // ─── Reorder Buffer entry ────────────────────────────────
  typedef struct packed {
    logic                    valid;
    logic                    ready;     // execution complete
    opcode_e                 op;
    logic [ARCH_TAG_W-1:0]   arch_dst;  // architectural destination
    logic [PHYS_TAG_W-1:0]   phys_dst;  // physical destination
    logic [PHYS_TAG_W-1:0]   old_phys;  // previous mapping (to free on commit)
    logic [DATA_WIDTH-1:0]   result;
    logic [DATA_WIDTH-1:0]   store_addr; // for ST
  } rob_entry_t;

  // ─── CDB broadcast ───────────────────────────────────────
  typedef struct packed {
    logic                   valid;
    logic [PHYS_TAG_W-1:0]  tag;    // physical register being written
    logic [DATA_WIDTH-1:0]  data;   // result value
    logic [ROB_TAG_W-1:0]   rob_id; // which ROB entry produced this
  } cdb_t;

  // ─── Commit packet (ROB → arch reg file) ─────────────────
  typedef struct packed {
    logic                    valid;
    logic [ARCH_TAG_W-1:0]   arch_dst;
    logic [PHYS_TAG_W-1:0]   phys_dst;
    logic [PHYS_TAG_W-1:0]   old_phys;
    logic [DATA_WIDTH-1:0]   result;
    opcode_e                 op;
  } commit_pkt_t;

  // ─── Execution unit latencies ────────────────────────────
  parameter int ALU_LATENCY = 1;
  parameter int MUL_LATENCY = 3;
  parameter int MEM_LATENCY = 2;

  // ─── Free list initial state ─────────────────────────────
  // p0–p7 pre-allocated to r0–r7 at reset
  // p8–p31 start in free list
  parameter int FREE_LIST_INIT = 32'hFFFF_FF00; // p8–p31 free

endpackage
