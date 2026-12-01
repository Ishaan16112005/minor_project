// Two harts: hart 0 spins until the interrupt service routine (hart 1,
// isr_base = 0x2000) has run 3 times. Run with +IRQ.
//  - hart 0 state (registers, PC) must survive every interrupt
//  - hart 1 must start at isr_base each time and stop exactly at mret
//  - hart 1's x0 must read as zero even after an instruction targets x0
//  - SYSTEM instructions other than mret (ebreak) must not end the ISR
#include "macros.h"
#define COUNTER 0x4100
TEST_BEGIN
    li   s0, COUNTER
    sw   x0, 0(s0)
    li   s1, 3
    li   s2, 0
    mret                                          // mret on hart 0 is a no-op
    li   s2, 0
wait:
    addi s2, s2, 1                                // hart 0 keeps working (and branching)
    lw   t0, 0(s0)
    blt  t0, s1, wait
    CHECK(1, s1, 3)
    li   t1, COUNTER
    CHECK(2, s0, COUNTER)
    li   gp, 3; blez s2, fail
    j    pass
TEST_END

.section .isr, "ax"
isr:
    j    1f                                       // jal x0: must not write hart 1's x0
1:  addi t0, x0, 5
    li   t1, 5
    bne  t0, t1, isr_fail
    lw   x0, 0(x0)                                // load into x0: also discarded
    add  t0, x0, x0
    bnez t0, isr_fail
    ebreak                                        // not mret: must not return
    li   s0, COUNTER
    lw   t2, 0(s0)
    addi t2, t2, 1
    sw   t2, 0(s0)
    mret
    // never executed (an instruction after mret would run here)
    li   t5, TOHOST
    li   t6, (99 << 1) | 1
    sw   t6, 0(t5)
isr_fail:
    li   t5, TOHOST
    li   t6, (98 << 1) | 1
    sw   t6, 0(t5)
3:  j    3b
