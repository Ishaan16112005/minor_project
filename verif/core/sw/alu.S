// RV32I integer ALU, immediate and upper-immediate instructions
#include "macros.h"
TEST_BEGIN
    li   a0, 0x12345678
    li   a1, 0x0000000f
    li   a2, 0x80000000
    li   a3, -7
    add  t0, a0, a1;   CHECK(1,  t0, 0x12345687)
    sub  t0, a0, a1;   CHECK(2,  t0, 0x12345669)
    sub  t0, a1, a0;   CHECK(3,  t0, 0xedcba997)
    sll  t0, a0, a1;   CHECK(4,  t0, 0x2b3c0000)
    srl  t0, a2, a1;   CHECK(5,  t0, 0x00010000)
    sra  t0, a2, a1;   CHECK(6,  t0, 0xffff0000)
    slt  t0, a3, a1;   CHECK(7,  t0, 1)
    slt  t0, a1, a3;   CHECK(8,  t0, 0)
    sltu t0, a3, a1;   CHECK(9,  t0, 0)
    sltu t0, a1, a3;   CHECK(10, t0, 1)
    xor  t0, a0, a3;   CHECK(11, t0, 0xedcba981)
    or   t0, a0, a1;   CHECK(12, t0, 0x1234567f)
    and  t0, a0, a3;   CHECK(13, t0, 0x12345678)
    li   t1, 33                                   // shift amounts use rs2[4:0]
    sll  t0, a1, t1;   CHECK(14, t0, 0x1e)
    addi t0, a0, -1;   CHECK(15, t0, 0x12345677)
    addi t0, x0, 2047; CHECK(16, t0, 2047)
    addi t0, x0, -2048; CHECK(17, t0, -2048)
    slti t0, a3, -6;   CHECK(18, t0, 1)
    slti t0, a3, -8;   CHECK(19, t0, 0)
    sltiu t0, a1, -1;  CHECK(20, t0, 1)            // -1 = 0xffffffff unsigned
    xori t0, a0, -1;   CHECK(21, t0, 0xedcba987)
    ori  t0, a1, 0x7f0; CHECK(22, t0, 0x7ff)
    andi t0, a0, 0x0f0; CHECK(23, t0, 0x70)
    slli t0, a1, 28;   CHECK(24, t0, 0xf0000000)
    srli t0, a2, 31;   CHECK(25, t0, 1)
    srai t0, a2, 31;   CHECK(26, t0, -1)
    lui  t0, 0xabcde;  CHECK(27, t0, 0xabcde000)
1:  auipc t0, 0x1
    la   t1, 1b
    sub  t0, t0, t1;   CHECK(28, t0, 0x1000)
    add  x0, a0, a1;   CHECK(29, x0, 0)            // x0 stays zero
    addi t0, x0, 0;    CHECK(30, t0, 0)
    j    pass
TEST_END
