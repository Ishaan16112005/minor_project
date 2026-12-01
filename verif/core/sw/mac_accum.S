// MAC.CFG clear / accumulate semantics
#include "macros.h"
#define LOAD_ROW(reg, r) MAC_LDW(reg, r, 0, 0); MAC_LDW(reg, r, 1, 1); MAC_LDW(reg, r, 2, 2); MAC_LDW(reg, r, 3, 3)
TEST_BEGIN
    li   s0, 0xfc03fe01;  LOAD_ROW(s0, 0)
    li   s0, 0x08f90605;  LOAD_ROW(s0, 1)
    li   s0, 0xf40b0af7;  LOAD_ROW(s0, 2)
    li   s0, 0x100ff20d;  LOAD_ROW(s0, 3)
    li   s1, 0xfb04fd02
    MAC_LDA(s1, 0, 0); MAC_LDA(s1, 1, 1); MAC_LDA(s1, 2, 2); MAC_LDA(s1, 3, 3)
    MAC_GO                                        // clear_acc resets to 1: starts from 0
    MAC_RDR(a0, 0);  CHECK(1, a0, -114)
    // second GO accumulates (clear auto-drops after a GO); x2 = [127,-128,1,-1]
    li   s1, 0xff01807f
    MAC_LDA(s1, 0, 0); MAC_LDA(s1, 1, 1); MAC_LDA(s1, 2, 2); MAC_LDA(s1, 3, 3)
    MAC_GO
    MAC_RDR(a0, 0);  CHECK(2, a0, -649)
    MAC_RDR(a1, 1);  CHECK(3, a1, -910)
    MAC_RDR(a2, 2);  CHECK(4, a2, 1269)
    MAC_RDR(a3, 3);  CHECK(5, a3, -1720)
    // explicit CFG(0): keep accumulating
    MAC_CFG(0)
    MAC_GO
    MAC_RDR(a0, 0);  CHECK(6, a0, -649 - 535)
    // CFG(1): next GO restarts from zero, later GOs accumulate again
    MAC_CFG(1)
    MAC_GO
    MAC_RDR(a0, 0);  CHECK(7, a0, -535)
    MAC_GO
    MAC_RDR(a0, 0);  CHECK(8, a0, -1070)
    // the last CFG before GO wins
    MAC_CFG(0)
    MAC_CFG(1)
    MAC_GO
    MAC_RDR(a0, 0);  CHECK(9, a0, -535)
    j    pass
TEST_END
