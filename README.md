# minor_project: RISC-V core + 4×4 MAC accelerator

A 5-stage RV32I pipeline with a 4×4 int8 weight-stationary systolic array
(16 MACs, 32-bit accumulators). The core reaches the array through custom-0 instructions
and has a small vector unit (ReLU / sigmoid / quantize / tanh) on custom-1.

```
rtl/
  mac_unit/        pe.sv -> 2_2_pe.sv -> 4_4_pe.sv   systolic array
                   mac_rx_ctrl.sv                     command decode, buffers, compute FSM
                   mac_unit_top.sv                    controller + array
  rv32im_core/     5-stage core (fetch / decode / execute / memory / writeback),
                   hazard unit, VPU, two-hart interrupt switching
                   hart_core_top.v                    top level: core + MAC unit
  files.f          compile order
tb/tb_accel.sv     full-system test: runs a program on the core and checks results
```

## Run

```
make sim     # Icarus Verilog, prints pass/fail per check
make wave    # same, plus GTKWave
make lint    # Verilator
```

## Custom instructions

MAC: I-type, opcode `0x0B` (custom-0). Data comes from `rs1`, indices come from the immediate.

| funct3 | Instruction | Effect | Immediate |
|---|---|---|---|
| 000 | MAC.LDW rs1 | W[row][col] = byte of rs1 | row [10:9], col [7:6], byte [5:4] |
| 001 | MAC.LDA rs1 | x[row] = byte of rs1 | row [10:9], byte [8:7] |
| 010 | MAC.CFG | clear_acc = imm[9] (next GO starts from 0) | clear [9] |
| 011 | MAC.GO | Y[c] = (clear ? 0 : Y[c]) + Σ_r W[r][c]·x[r], 7 cycles, non-blocking | none |
| 100 | MAC.RDR rd | rd = Y[col] (stalls while busy) | col [10:9] |
| 101 | MAC.STAT rd | rd = {done, busy} (never stalls) | none |

VPU: R-type, opcode `0x2B` (custom-1): `000` ReLU, `001` sigmoid (Q24.8), `010` quantize
(rs2 = {shift[23:16], scale[15:0]}, clamp to int8), `011` tanh (Q24.8).

With GNU as: `.insn i 0x0B, 0, x0, t0, (row<<9)|(col<<6)` is MAC.LDW,
`.insn r 0x2B, 0, 0, rd, rs1, x0` is VPU.RELU.
