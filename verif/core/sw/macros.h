// Helpers for directed tests. Pass/fail is reported by storing to TOHOST:
//   1 = pass, (n << 1) | 1 = check number n failed.
#define TOHOST 0xFFF0

// custom-0: MAC accelerator   (row/col/byte fields as in the README)
#define MAC_LDW(rs, row, col, b) .insn i 0x0B, 0, x0, rs, (((row) << 9) | ((col) << 6) | ((b) << 4))
#define MAC_LDA(rs, row, b)      .insn i 0x0B, 1, x0, rs, (((row) << 9) | ((b) << 7))
#define MAC_CFG(clr)             .insn i 0x0B, 2, x0, x0, ((clr) << 9)
#define MAC_GO                   .insn i 0x0B, 3, x0, x0, 0
#define MAC_RDR(rd, col)         .insn i 0x0B, 4, rd, x0, ((col) << 9)
#define MAC_STAT(rd)             .insn i 0x0B, 5, rd, x0, 0

// custom-1: vector/activation unit
#define VPU_RELU(rd, rs1)        .insn r 0x2B, 0, 0, rd, rs1, x0
#define VPU_SIGM(rd, rs1)        .insn r 0x2B, 1, 0, rd, rs1, x0
#define VPU_QUANT(rd, rs1, rs2)  .insn r 0x2B, 2, 0, rd, rs1, rs2
#define VPU_TANH(rd, rs1)        .insn r 0x2B, 3, 0, rd, rs1, x0

// check n: reg must equal val (uses gp and t6)
#define CHECK(n, reg, val)       li gp, n; li t6, val; bne reg, t6, fail

#define TEST_BEGIN  .section .text; .globl _start; _start:

#define TEST_END \
pass: li t6, 1; li t5, TOHOST; sw t6, 0(t5); 1: j 1b; \
fail: slli gp, gp, 1; ori gp, gp, 1; li t5, TOHOST; sw gp, 0(t5); 2: j 2b
