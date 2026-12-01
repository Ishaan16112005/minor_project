// 4x4 int8 matrix-vector product through the MAC accelerator.
// Each weight row is packed into one register and loaded through the four
// byte lanes, so every LDW byte-select is used.
#include "macros.h"
#define LOAD_ROW(reg, r) MAC_LDW(reg, r, 0, 0); MAC_LDW(reg, r, 1, 1); MAC_LDW(reg, r, 2, 2); MAC_LDW(reg, r, 3, 3)
TEST_BEGIN
    // W = [[1,-2,3,-4],[5,6,-7,8],[-9,10,11,-12],[13,-14,15,16]]   x = [2,-3,4,-5]
    li   s0, 0xfc03fe01;  LOAD_ROW(s0, 0)
    li   s0, 0x08f90605;  LOAD_ROW(s0, 1)
    li   s0, 0xf40b0af7;  LOAD_ROW(s0, 2)
    li   s0, 0x100ff20d;  LOAD_ROW(s0, 3)
    li   s1, 0xfb04fd02
    MAC_LDA(s1, 0, 0); MAC_LDA(s1, 1, 1); MAC_LDA(s1, 2, 2); MAC_LDA(s1, 3, 3)
    MAC_STAT(t0);       CHECK(1, t0, 0)          // idle, no result yet
    MAC_CFG(1)
    MAC_GO
    MAC_RDR(a0, 0)                                // stalls until the array is done
    MAC_RDR(a1, 1)
    MAC_RDR(a2, 2)
    MAC_RDR(a3, 3)
    CHECK(2, a0, -114)
    CHECK(3, a1, 88)
    CHECK(4, a2, -4)
    CHECK(5, a3, -160)
    MAC_STAT(t0);       CHECK(6, t0, 2)          // done
    // extremes: all weights and activations = -128 -> each column 4*16384
    li   s0, 0x80808080
    LOAD_ROW(s0, 0); LOAD_ROW(s0, 1); LOAD_ROW(s0, 2); LOAD_ROW(s0, 3)
    MAC_LDA(s0, 0, 3); MAC_LDA(s0, 1, 2); MAC_LDA(s0, 2, 1); MAC_LDA(s0, 3, 0)
    MAC_CFG(1)
    MAC_GO
    MAC_RDR(a0, 0);     CHECK(7, a0, 65536)
    MAC_RDR(a3, 3);     CHECK(8, a3, 65536)
    // 127 x -128 mix in one column
    li   s0, 0x7f7f7f7f
    MAC_LDW(s0, 0, 2, 0); MAC_LDW(s0, 2, 2, 3)
    MAC_CFG(1)
    MAC_GO
    MAC_RDR(a2, 2);     CHECK(9, a2, 256)                   // 127*-128*2 + -128*-128*2
    j    pass
TEST_END
