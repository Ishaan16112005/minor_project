// Forwarding (EX/MEM and MEM/WB), load-use stalls, store-data forwarding,
// branches and JALR on just-produced values
#include "macros.h"
TEST_BEGIN
    la   s0, buf
    li   a0, 1
    addi a1, a0, 1          // MEM -> EX (rs1)
    add  a2, a1, a0         // MEM (rs1) and WB (rs2)
    add  a3, a2, a2         // both operands from MEM
    CHECK(1, a3, 6)
    addi t0, x0, 10
    nop
    add  t1, t0, t0         // WB -> EX
    CHECK(2, t1, 20)
    sw   a3, 0(s0)
    lw   a4, 0(s0)
    addi a5, a4, 1          // load-use (stall one cycle)
    CHECK(3, a5, 7)
    lw   a4, 0(s0)
    add  a5, a0, a4         // load-use on rs2
    CHECK(4, a5, 7)
    lw   a4, 0(s0)
    sw   a4, 4(s0)          // load -> store data
    lw   a6, 4(s0)
    CHECK(5, a6, 6)
    addi a7, x0, 0x55
    sw   a7, 8(s0)          // store data forwarded from MEM
    lw   t0, 8(s0)
    CHECK(6, t0, 0x55)
    addi t2, x0, 3
    beq  t2, a2, 1f         // branch on forwarded values (a2 = 3)
    j    fail
1:  lw   t3, 0(s0)
    bne  t3, a3, fail       // branch right after a load (load-use on branch)
    la   t4, 2f
    jalr x0, 0(t4)          // jalr on a forwarded register
    j    fail
2:  li   s1, 0
    li   s2, 0
    addi s1, s1, 1          // dependent chain
    addi s1, s1, 1
    addi s1, s1, 1
    addi s1, s1, 1
    CHECK(7, s1, 4)
    add  x0, s1, s1         // writes to x0 must not be forwarded
    add  t0, x0, x0
    CHECK(8, t0, 0)
    lw   x0, 0(s0)
    addi t0, x0, 0
    CHECK(9, t0, 0)
    j    pass
TEST_END

.section .data
buf: .word 0, 0, 0, 0
