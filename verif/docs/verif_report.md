# Verification report: RV32I core + 4×4 MAC accelerator

UVM 1.2 environment, run with Synopsys VCS X-2025.06-SP1. Everything lives under `verif/`. RTL is only changed by the bug fixes listed in [section 5](#5-bugs-found-and-rtl-fixes).

## 1. How to run

```sh
source /nfsTOOLS/synopsys_tools
cd verif

make mac  TEST=mac_rand_test SEED=7               # block level (mac_unit_top)
make core TEST=core_hex_test HEX=mac_matmul       # system level, directed program (verif/core/sw/*.S)
make core TEST=core_irq_test SEED=3 HEX=none      # system level, random program
make core TEST=core_hex_test HEX=irq_mret PLUS=+IRQ
make regress SEEDS=5                              # everything; summary in sim/regress/summary.txt
make cov                                          # sim/cov_mac/dashboard.html, sim/cov_core/dashboard.html
make core TEST=... WAVES=1 ; make verdi ENV=core TEST=... SEED=...   # waveforms (FSDB)
```

Knobs:
- `VERB=UVM_HIGH` prints every MAC command and every retired instruction.
- `COV=0` gives a faster compile without coverage.
- `PLUS="+IWAIT=25 +DWAIT=25 +IRQ +MAX_CYCLES=n"` passes extra plusargs to the core tests.

A test passes when the log ends with `*** TEST PASSED ***`; `make` returns non-zero otherwise. Each run directory (`sim/<env>/<test>_<seed>/run.log`) keeps its full UVM log.

## 2. Testbench architecture

### 2.1 Block level: `mac_unit_top` (`verif/mac/`)

```
 mac_seq_lib ──► sequencer ──► driver ──► mac_if ──► mac_unit_top ◄── mac_sva (bound into mac_rx_ctrl)
                                             │
                                       monitor ──┬──► scoreboard (mac_ref_model)
                                                 └──► coverage
```

- **Driver:** holds every command until `ready`, except MAC.STAT, which the core issues even while busy. A knob pulses commands while the array is busy to test that they are ignored.
- **Reference model:** keeps W[4][4], x[4], Y[4] and the clear flag. On GO it computes `Y[c] = (clear ? 0 : Y[c]) + Σr W[r][c]·x[r]` with 32-bit wraparound. It also models the busy/done timeline cycle by cycle.
- **Scoreboard:** checks every MAC.RDR value, every MAC.STAT value, and the `busy` flag on every observed command.
- **Assertions:**
  - `ready == !busy`
  - an accepted GO keeps the array busy for exactly 7 cycles
  - `phase` is a one-cycle pulse after GO
  - `done` rises when `busy` falls, and GO clears it
  - weights and activations are stable while busy
  - no X on outputs

### 2.2 System level: `hart_core_top` (`verif/core/`)

```
                  ┌────────── imem agent (zero-latency read, random i-wait states)
 program image ──►│ mem_model
 (asm or random)  └────────── dmem agent (read/write, random d-wait states, TOHOST detection)
                                     │
 irq agent ───────► hart_core_top ◄──┘           core_sva (bound into core_top)
                        │  RVFI trace + hart tag (hierarchical, +define+RVFI_DEBUG)
                        ▼
                  rvfi_monitor ──┬──► scoreboard: lock-step ISS (RV32I + MAC + VPU, 2 harts)
                                 └──► coverage (+ pipeline probes via pipe_if)
```

**Reference ISS.** Every retired instruction is stepped in an instruction-set simulator. The ISS has two banked register files and two PCs, and it reuses the block-level MAC model. The scoreboard compares:
- the retired PC with the ISS's next PC for that hart, which detects lost, duplicated or wrongly redirected instructions
- the fetched instruction word
- the next PC
- the destination register and its value
- the load/store address, byte mask and store data
- at the end of the test, the whole memory image

MAC.STAT depends on timing, so it is only checked for legal values ({0} before the first GO, {1, 2} after it) and then copied into the ISS.

**End of test.** Programs store to `TOHOST` (0xFFF0): `1` means pass, `(n<<1)|1` means self-check #n failed.

**Assertions** (in addition to `mac_sva`, which is also bound into the core's MAC unit):
- the PC is never X
- loads and stores are mutually exclusive and word-aligned
- no write strobe has an empty byte mask
- MAC commands are only issued when the accelerator is ready, exactly once each, and never while execute is stalled
- nothing is flushed while the pipeline is frozen

## 3. Tests

| Test | Level | What it does |
|---|---|---|
| `mac_smoke_test` | block | known matrix, one GO, read back (Y = 90, 100, 110, 120), then accumulate |
| `mac_rand_test` | block | 80 random load/CFG/GO/poll/read iterations, then 1500 fully random commands (including reserved funct3) |
| `mac_corner_test` | block | ±127/−128 extremes, accumulate twice, every byte lane of LDW/LDA |
| `mac_accum_test` | block | CFG clear/accumulate rules (reset value, auto-clear after GO, last CFG wins) |
| `mac_busy_cmd_test` | block | LDW/LDA/CFG/GO pulsed while busy must be ignored |
| `mac_reset_test` | block | asynchronous resets at random points, including mid-computation |
| `core_hex_test` + `alu`, `branch_jump`, `load_store`, `hazards` | system | self-checking RV32I programs |
| `core_hex_test` + `mac_matmul`, `mac_accum`, `mac_nonblocking` | system | accelerator through custom-0 instructions |
| `core_hex_test` + `vpu` | system | ReLU / sigmoid / tanh / quantize at every region boundary |
| `core_hex_test` + `irq_mret` (`+IRQ`) | system | two harts: ISR runs 3 times; checks hart-0 state, ISR restart, `x0` on hart 1, `ebreak` ≠ `mret`, `mret` on hart 0 is a no-op |
| `core_rand_test` | system | ~480-instruction constrained-random program (ALU, loads/stores, forward branches, JAL/JALR, MAC, VPU, dense register dependencies) |
| `core_rand_waitstate_test` | system | same, with 25 % instruction- and data-port wait states |
| `core_mac_stress_test` | system | MAC/VPU-heavy program with wait states |
| `core_irq_test` | system | random program + random ISR + random interrupts + wait states |
| `core_irq_dense_test` | system | interrupts every 2–40 cycles, MAC-heavy, 20 % wait states |
| `core_reset_test` | system | asynchronous reset mid-program, with an interrupt held across reset release |

`make regress` runs the 6 block tests and 6 random system tests with 5 seeds each, plus the 9 directed programs twice each (with and without 25 % wait states): **78 runs, about 4.5 minutes**.

## 4. Results and coverage

Final regression (`make regress SEEDS=5`, fixed RTL): **78 / 78 passed.**

Code coverage is collected on the DUT only (`-cm_hier`). The core figures exclude nothing else.

| Env | Line | Cond | Toggle | FSM | Branch | Assert | Functional |
|---|---|---|---|---|---|---|---|
| MAC block (`mac_unit_top`) | 99.6 % | 100 % | 100 % | n/a | 98.4 % | 94.4 % ¹ | 98.8 % |
| System (`hart_core_top`) | 93.4 % | 94.7 % | 85.5 % | 80.0 % | 90.3 % | 93.2 % ¹ | 99.9 % |

¹ The assert column includes UVM-library assertions that never trigger. Every design assertion passed, and every design cover property was hit.

Functional coverage per covergroup:

| Covergroup | Coverage | What it measures |
|---|---|---|
| `cg_retire` | 100 % | every instruction × hart, branches taken / not taken, load/store byte offsets |
| `cg_pipe` | 100 % | forwarding paths, load-use, branch flush, MAC stall per op, wait states crossed with hazards |
| `cg_irq` | 100 % | interrupt in each hart state × MAC busy / branch in execute / stall |
| `cg_switch` | 100 % | cross-hart redirect (bug 2 scenario), mret |
| `cg_vpu` | 99.3 % | op × input region, quantize clamping |
| MAC `cg_ldw`, `cg_lda`, `cg_read` | 100 % | every W/x position × byte lane × value class, RDR columns, STAT states |
| MAC `cg_cmd` | 99.7 % | op × previous op, op while busy |
| MAC `cg_go` | 94.4 % | clear/accumulate × gap to previous GO (missing: back-to-back GO with clear) |

Each scoreboard was shown to detect real faults:
- Two deliberate mutants of the MAC RTL were caught: latency off by one (229 assertion failures plus STAT/busy mismatches) and an unsigned product (468 wrong results).
- The original RTL fails every interrupt test (section 5).

**Code that is deliberately not covered:**
- The `default` arms of `pc_mux`, `pc_adder`, `src_mux` and `write_back_mux`, which the decoder never selects.
- The illegal-state default of the hart FSM.
- The misaligned-access path in `lsu.v`. The random generator never produces misaligned accesses, because the core has no trap support and so there is no defined correct result (see 6.1).

## 5. Bugs found and RTL fixes

All four bugs are in the two-hart interrupt mechanism. Interrupt-free programs, the MAC and the VPU had no functional bugs. Logs from the original RTL are in `verif/docs/logs/before_fix/`.

### Bug 1: hart 1's `x0` was not hardwired to zero
- **Where:** `regfile.v`, `hazard_unit.v`
- **Symptom:** on hart 1, `jal x0, …`, `lw x0, …` and similar instructions wrote the register, and later reads of `x0` returned that value. For example, `slli x21, x0, 19` gave 0x80580000 (`core_irq_test_seed2.log`), and `j label; addi t0, x0, 5` gave the wrong `t0` (`irq_mret.log`).
- **Cause:** registers are addressed `{hart_id, reg}`, but the "is x0" checks compared all 6 bits against 0, and hart 1's x0 is address 32. Writes, reads and the forwarding / load-use comparisons all made this mistake.
- **Fix:** compare only `addr[4:0]` in the regfile and in the five hazard-unit comparisons.

### Bug 2: a branch resolving after a hart switch redirected the wrong hart
- **Where:** `fetch_block.v`, `hazard_unit.v`, `core_top.v`
- **Symptom:** in `core_irq_test_seed2.log`, hart 0's `bgeu` at 0xb8 resolved just after the interrupt. Hart **1** jumped to 0xc8 and ran hart 0's code with hart 1's registers. The branch flush also discarded the first ISR instruction.
- **Cause:** the PC mux and the flushes used `pc_src` without checking which hart the instruction in execute belonged to. Hart-0 instructions still in the pipeline at a switch can be branches.
- **Fix:**
  - The hart tag of the instruction in execute (`de_rb_waddr[5]`) now selects which PC the target goes to.
  - A hart-0 branch that resolves while hart 1 runs updates hart 0's saved PC.
  - A hart-1 branch that resolves after `mret` is dropped, because hart 1 always restarts at `isr_base`.
  - The fetch and decode stages are flushed only if they hold an instruction of the branching hart (new hazard-unit inputs `jubr_flush_fd_i` / `jubr_flush_de_i` replace `jubr_en_i`).

### Bug 3: the instruction after `mret` was executed, and `mret` could fire from the wrong path
- **Where:** `core_top.v`, `Decoder.v`
- **Symptom:** after `mret` at 0x2058, hart 1 still executed 0x205c, a guard instruction that should never run (`core_irq_test_seed1.log`).
- **Cause:** `mret` switched harts from the decode stage combinationally, while the instruction behind it had already been fetched for hart 1. It also fired while decode was stalled, or while it was being flushed by an older taken branch.
- **Fix:**
  - `mret_fire = mret & hart_id_fd & ~stall_fd & ~flush_de`, so the switch happens only when `mret` actually leaves decode.
  - The same signal flushes the FD register, dropping the hart-1 instruction fetched behind it.
  - `mret` on hart 0 is a no-op.
- **Related decode fix:** any non-zero SYSTEM encoding (`ebreak`, `csrrw`, …) used to decode as `mret`, which could end an ISR early. Only `0x30200073` is now `mret`; other SYSTEM instructions decode as illegal, which on this core means no-op (there are no traps).

### Bug 4: hart 1 could resume at a stale PC after `mret`
- **Where:** `fetch_block.v`
- **Found by:** the dense-interrupt test, after bugs 1–3 were fixed.
- **Symptom:** hart 1 started at `mret+8` instead of `isr_base`, ran into the guard code, spun forever, and starved hart 0 (`core_irq_dense_test_seed1.log`: 42,719 hart-1 instructions, 23 hart-0 instructions, timeout).
- **Cause:** hart 1's PC is reloaded with `isr_base` through the normal PC update while hart 0 runs, and that update is blocked by `stall_pc`. If a wait state covered the single hart-0 cycle before the next interrupt, the reload never happened.
- **Fix:** hart 1's PC register only honours `stall_pc` while hart 1 is fetching (`stall_pc_i & hart_id_i`).

**Before / after:** with the original RTL, `core_irq_test` stops at the 20-mismatch limit on every seed, `irq_mret` fails with 18 mismatches, and `core_irq_dense_test` times out. With the fixes, the full 78-run regression passes. Total RTL change: 5 files, about 50 lines (`git diff rtl/`).

## 6. Known limitations and notes (not changed)

1. **No traps.**
   - Illegal instructions and misaligned loads/stores are flagged (`illegal_instr`, `invalid_mem_access`), but those signals are not used.
   - A misaligned store still asserts `mem_wen_o`, with an empty byte mask.
   - A misaligned load returns a sign-extended byte read from address 0.
   - The ISS reports both cases as unsupported, and `core_sva.a_wen_has_mask` flags the write strobe.
   - Fixing this needs a trap/exception design decision, so it is left to the authors.
2. **No M extension.** The README and `rv32im_core_top.yaml` say RV32IM, but `mul`/`div` decode as illegal. They also still write 0 to `rd`, because `rb_wen` is set before the illegal check.
3. **Interrupts are not latched.** A pulse on `irq_i` while hart 1 is already running is lost; the tests treat this as intended behaviour.
4. **RVFI bubbles.** A bubble created by `flush_fd` travels down the RVFI pipeline as a "valid" instruction with `insn = 0`, because the FD register has no valid bit. This only affects the debug trace; the monitor filters `insn == 0`.
5. **README is out of date.** It mentions `tb/tb_accel.sv` and an Icarus Makefile that are not in the repository.

## 7. File map

```
verif/
  Makefile                 flows (see section 1)
  scripts/regress.sh       regression runner
  common/rv_pkg.sv         encodings, MAC/VPU golden functions, disassembler, classifier
  mac/                     block-level env: tb/ (if, top, SVA)  env/mac_pkg.sv  seq/  tests/
  core/                    system-level env: tb/ (5 interfaces, top, SVA)  env/core_pkg.sv
                           seq/core_seq_lib.sv (random program generator, irq sequence)
                           tests/core_test_lib.sv   sw/ (directed asm, linker script, hex tool)
  docs/verif_report.md     this file;  docs/logs/before_fix/  logs from the original RTL
```
