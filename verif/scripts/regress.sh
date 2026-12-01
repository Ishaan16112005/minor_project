#!/bin/bash
# ---------------------------------------------------------------------------
# Regression: every block-level and system-level test over $SEEDS seeds.
# Called by 'make regress' (SIM and SEEDS come from the Makefile).
# Directed programs also run with random wait states and, for irq_mret, IRQs.
# ---------------------------------------------------------------------------
SIM=${SIM:?}
SEEDS=${SEEDS:-3}
OUT=$SIM/regress
mkdir -p "$OUT"
SUMMARY=$OUT/summary.txt
: > "$SUMMARY"
pass=0; fail=0

MAC_TESTS="mac_smoke_test mac_rand_test mac_corner_test mac_accum_test mac_busy_cmd_test mac_reset_test"
CORE_RAND="core_rand_test core_rand_waitstate_test core_mac_stress_test core_irq_test core_irq_dense_test core_reset_test"
HEXES="alu branch_jump load_store hazards mac_matmul mac_accum mac_nonblocking vpu irq_mret"

# run <env> <name> <seed> <plusargs...>
run() {
  local env=$1 name=$2 seed=$3; shift 3
  local dir=$SIM/$env/$name
  mkdir -p "$dir"
  ( cd "$dir" && "$SIM/$env/simv" +ntb_random_seed=$seed +UVM_VERBOSITY=UVM_LOW \
        -cm line+cond+fsm+tgl+branch+assert -cm_name "$name" "$@" -l run.log > /dev/null 2>&1 )
  local res detail
  if grep -q "TEST PASSED" "$dir/run.log"; then res=PASS; pass=$((pass+1))
  else res=FAIL; fail=$((fail+1)); fi
  detail=$(grep -ho "retired hart0=[0-9]* hart1=[0-9]*\|RDR checked=[0-9]*" "$dir/run.log" | head -1)
  printf "%-4s  %-5s %-44s %s\n" "$res" "$env" "$name" "$detail" | tee -a "$SUMMARY"
}

for s in $(seq 1 "$SEEDS"); do
  for t in $MAC_TESTS; do run mac "${t}_$s" "$s" +UVM_TESTNAME=$t; done
  for t in $CORE_RAND; do run core "${t}_$s" "$s" +UVM_TESTNAME=$t; done
done
for h in $HEXES; do
  extra=""; [ "$h" = irq_mret ] && extra="+IRQ"
  run core "hex_${h}" 1 +UVM_TESTNAME=core_hex_test +HEX=$SIM/hex/$h.hex $extra
  run core "hex_${h}_wait" 7 +UVM_TESTNAME=core_hex_test +HEX=$SIM/hex/$h.hex +IWAIT=25 +DWAIT=25 $extra
done

echo "---------------------------------------------------------------" | tee -a "$SUMMARY"
echo "PASSED: $pass   FAILED: $fail   (logs: $SIM/<env>/<test>/run.log)" | tee -a "$SUMMARY"
[ "$fail" -eq 0 ]
