// MAC.GO is non-blocking: the core keeps executing; MAC.STAT never stalls;
// MAC.RDR / LDW issued while busy wait for the array.
#include "macros.h"
TEST_BEGIN
    li   s0, 0x01010101                           // all weights = 1
    MAC_LDW(s0,0,0,0); MAC_LDW(s0,0,1,0); MAC_LDW(s0,0,2,0); MAC_LDW(s0,0,3,0)
    MAC_LDW(s0,1,0,0); MAC_LDW(s0,1,1,0); MAC_LDW(s0,1,2,0); MAC_LDW(s0,1,3,0)
    MAC_LDW(s0,2,0,0); MAC_LDW(s0,2,1,0); MAC_LDW(s0,2,2,0); MAC_LDW(s0,2,3,0)
    MAC_LDW(s0,3,0,0); MAC_LDW(s0,3,1,0); MAC_LDW(s0,3,2,0); MAC_LDW(s0,3,3,0)
    li   s1, 0x04030201                           // x = [1,2,3,4]
    MAC_LDA(s1,0,0); MAC_LDA(s1,1,1); MAC_LDA(s1,2,2); MAC_LDA(s1,3,3)
    MAC_CFG(1)
    MAC_GO
    MAC_STAT(t0)                                  // never stalls: busy (1) or already done (2)
    li   t1, 1
    li   t2, 2
    beq  t0, t1, 1f
    li   gp, 1; bne t0, t2, fail
1:  addi a0, x0, 1                                // independent work overlaps the computation
    addi a0, a0, 1
    addi a0, a0, 1
    addi a0, a0, 1
    CHECK(2, a0, 4)
    MAC_LDA(s1, 0, 3)                             // waits for the array, then x[0] = 4
    MAC_RDR(a1, 1);  CHECK(3, a1, 10)            // result of the first GO (1+2+3+4)
    MAC_STAT(t0);    CHECK(4, t0, 2)
    MAC_GO                                        // accumulate with x = [4,2,3,4]
    MAC_GO                                        // second GO waits for the first
    MAC_RDR(a1, 3);  CHECK(5, a1, 10 + 13 + 13)
    j    pass
TEST_END
