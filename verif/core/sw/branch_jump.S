// Branches (taken / not taken, signed / unsigned), JAL, JALR and a backward loop
#include "macros.h"
TEST_BEGIN
    li   a0, -1
    li   a1, 1
    li   gp, 1;  beq  a0, a0, 1f;  j fail
1:  li   gp, 2;  beq  a0, a1, fail
    li   gp, 3;  bne  a0, a1, 1f;  j fail
1:  li   gp, 4;  bne  a1, a1, fail
    li   gp, 5;  blt  a0, a1, 1f;  j fail
1:  li   gp, 6;  blt  a1, a0, fail
    li   gp, 7;  bge  a1, a0, 1f;  j fail
1:  li   gp, 8;  bge  a0, a1, fail
    li   gp, 9;  bge  a1, a1, 1f;  j fail
1:  li   gp, 10; bltu a1, a0, 1f;  j fail
1:  li   gp, 11; bltu a0, a1, fail
    li   gp, 12; bgeu a0, a1, 1f;  j fail
1:  li   gp, 13; bgeu a1, a0, fail
    // JAL writes the return address (pc+4)
    jal  ra, 2f
3:  j    fail
2:  la   t0, 3b
    li   gp, 14; bne ra, t0, fail
    // JALR to a computed target, bit 0 of the target is cleared
    la   t1, 4f
    addi t1, t1, 1
    jalr s0, 0(t1)
5:  j    fail
4:  la   t0, 5b
    li   gp, 15; bne s0, t0, fail
    // JALR with offset, rd = x0
    la   t1, 6f
    jalr x0, -4(t1)
    j    fail
    j    fail
    j    7f
6:  j    fail
7:  // backward loop: sum 1..10
    li   t0, 0
    li   t1, 10
8:  add  t0, t0, t1
    addi t1, t1, -1
    bnez t1, 8b
    CHECK(16, t0, 55)
    // call / return
    li   a0, 5
    call double_it
    CHECK(17, a0, 10)
    j    pass
double_it:
    add  a0, a0, a0
    ret
TEST_END
