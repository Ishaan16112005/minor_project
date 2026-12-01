// Byte / half / word loads and stores at every legal offset, sign/zero extension
#include "macros.h"
TEST_BEGIN
    la   s0, buf
    li   a0, 0x8899aabb
    sw   a0, 0(s0)
    lw   t0, 0(s0);   CHECK(1, t0, 0x8899aabb)
    lb   t0, 0(s0);   CHECK(2, t0, 0xffffffbb)
    lb   t0, 1(s0);   CHECK(3, t0, 0xffffffaa)
    lb   t0, 2(s0);   CHECK(4, t0, 0xffffff99)
    lb   t0, 3(s0);   CHECK(5, t0, 0xffffff88)
    lbu  t0, 0(s0);   CHECK(6, t0, 0xbb)
    lbu  t0, 3(s0);   CHECK(7, t0, 0x88)
    lh   t0, 0(s0);   CHECK(8, t0, 0xffffaabb)
    lh   t0, 2(s0);   CHECK(9, t0, 0xffff8899)
    lhu  t0, 0(s0);   CHECK(10, t0, 0xaabb)
    lhu  t0, 2(s0);   CHECK(11, t0, 0x8899)
    li   a1, 0x11
    sb   a1, 1(s0)
    lw   t0, 0(s0);   CHECK(12, t0, 0x889911bb)
    sb   a1, 3(s0)
    lw   t0, 0(s0);   CHECK(13, t0, 0x119911bb)
    li   a1, 0x7f22
    sh   a1, 2(s0)
    lw   t0, 0(s0);   CHECK(14, t0, 0x7f2211bb)
    sh   a1, 0(s0)
    lw   t0, 0(s0);   CHECK(15, t0, 0x7f227f22)
    lb   t0, 1(s0);   CHECK(16, t0, 0x7f)
    li   a1, 0x55
    sb   a1, 0(s0)
    sb   a1, 2(s0)
    lw   t0, 0(s0);   CHECK(17, t0, 0x7f557f55)
    // negative offsets and back-to-back store/load
    addi s1, s0, 16
    li   a2, 0xcafef00d
    sw   a2, -12(s1)
    lw   t0, 4(s0);   CHECK(18, t0, 0xcafef00d)
    lhu  t0, -10(s1); CHECK(19, t0, 0xcafe)
    // load of initialised data
    la   s2, table
    lw   t0, 8(s2);   CHECK(20, t0, 0x00c0ffee)
    j    pass
TEST_END

.section .data
buf:   .word 0, 0, 0, 0
table: .word 0x11111111, 0x22222222, 0x00c0ffee
