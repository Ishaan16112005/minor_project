# ---------------------------------------------------------------------------
# UVM verification flows for minor_project (Synopsys VCS + UVM 1.2)
#
#   source /nfsTOOLS/synopsys_tools        # once per shell
#
#   make mac  TEST=mac_rand_test SEED=7                 block-level MAC env
#   make core TEST=core_hex_test HEX=mac_matmul         system env, directed program
#   make core TEST=core_rand_test SEED=3                system env, random program
#   make sw                                             assemble verif/core/sw/*.S
#   make regress [SEEDS=5]                              all tests, pass/fail table
#   make cov                                            coverage reports (urg), one per env
#   make verdi ENV=core TEST=... SEED=...               waveforms (needs WAVES=1 run)
#   make clean
#
# Knobs: VERB=UVM_LOW|UVM_MEDIUM|UVM_HIGH   WAVES=1 (dump FSDB)   COV=0 (no coverage)
#        PLUS="+extra +plusargs"
# ---------------------------------------------------------------------------
SHELL   := /bin/bash
VERIF   := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
REPO    := $(abspath $(VERIF)/..)
SIM     := $(VERIF)/sim

TEST    ?=
SEED    ?= 1
VERB    ?= UVM_LOW
WAVES   ?= 0
COV     ?= 1
HEX     ?= alu
SEEDS   ?= 3
PLUS    ?=
ENV     ?= core

COV_TYPES := line+cond+fsm+tgl+branch+assert

VCS_OPTS := -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
            -lca -kdb -debug_access+all +lint=TFIPC-L +vcs+lic+wait \
            -assert svaext -suppress=SV-LCM-PPWI \
            +define+FSDB
ifeq ($(COV),1)
VCS_OPTS += -cm $(COV_TYPES) -cm_tgl mda
SIM_COV   = -cm $(COV_TYPES)
endif

MAC_SRCS  := $(shell find $(REPO)/rtl/mac_unit $(VERIF)/common $(VERIF)/mac -name '*.sv' -o -name '*.f')
CORE_SRCS := $(shell find $(REPO)/rtl $(VERIF)/common $(VERIF)/core $(VERIF)/mac/tb -name '*.sv' -o -name '*.v' -o -name '*.f')

.PHONY: all mac core comp_mac comp_core sw regress cov verdi clean help
all: help
help:
	@sed -n '2,20p' $(VERIF)/Makefile

# ---------------- compile ----------------
$(SIM)/mac/simv: $(MAC_SRCS)
	@mkdir -p $(SIM)/mac
	cd $(REPO) && vcs $(VCS_OPTS) $(if $(filter 1,$(COV)),-cm_hier verif/mac/cov_hier.cfg) -top mac_tb_top -f verif/mac/mac.f \
	    -Mdir=$(SIM)/mac/csrc -o $(SIM)/mac/simv -cm_dir $(SIM)/mac/simv.vdb -l $(SIM)/mac/comp.log

$(SIM)/core/simv: $(CORE_SRCS)
	@mkdir -p $(SIM)/core
	cd $(REPO) && vcs $(VCS_OPTS) $(if $(filter 1,$(COV)),-cm_hier verif/core/cov_hier.cfg) +define+RVFI_DEBUG -top core_tb_top -f verif/core/core.f \
	    -Mdir=$(SIM)/core/csrc -o $(SIM)/core/simv -cm_dir $(SIM)/core/simv.vdb -l $(SIM)/core/comp.log

comp_mac:  $(SIM)/mac/simv
comp_core: $(SIM)/core/simv

# ---------------- run ----------------
WAVE_ARGS = $(if $(filter 1,$(WAVES)),+fsdb,)

mac: $(SIM)/mac/simv
	@test -n "$(TEST)" || { echo "set TEST=<mac_*_test>"; exit 1; }
	@mkdir -p $(SIM)/mac/$(TEST)_$(SEED)
	cd $(SIM)/mac/$(TEST)_$(SEED) && $(SIM)/mac/simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) \
	    +UVM_VERBOSITY=$(VERB) $(WAVE_ARGS) $(SIM_COV) -cm_name $(TEST)_$(SEED) $(PLUS) -l run.log \
	    | grep -E "UVM_(ERROR|FATAL) [^:]|\*\*\* TEST|\[SB\]|Error|Offending" ; \
	    grep -q "TEST PASSED" run.log

# core tests need a program: HEX=<name> (verif/core/sw/<name>.S) unless the test generates one
core: $(SIM)/core/simv sw
	@test -n "$(TEST)" || { echo "set TEST=<core_*_test>"; exit 1; }
	@mkdir -p $(SIM)/core/$(TEST)_$(HEX)_$(SEED)
	cd $(SIM)/core/$(TEST)_$(HEX)_$(SEED) && $(SIM)/core/simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) \
	    +UVM_VERBOSITY=$(VERB) +HEX=$(SIM)/hex/$(HEX).hex $(WAVE_ARGS) $(SIM_COV) \
	    -cm_name $(TEST)_$(HEX)_$(SEED) $(PLUS) -l run.log \
	    | grep -E "UVM_(ERROR|FATAL) [^:]|\*\*\* TEST|\[SB\]|\[TOHOST\]|Error|Offending" ; \
	    grep -q "TEST PASSED" run.log

# ---------------- software ----------------
sw:
	@$(MAKE) --no-print-directory -C $(VERIF)/core/sw OUT=$(SIM)/hex

# ---------------- regression / coverage ----------------
regress: $(SIM)/mac/simv $(SIM)/core/simv sw
	@SEEDS=$(SEEDS) SIM=$(SIM) $(VERIF)/scripts/regress.sh

cov:
	cd $(SIM) && urg -full64 -dir $(SIM)/mac/simv.vdb  -report $(SIM)/cov_mac  -format both -log $(SIM)/urg_mac.log
	cd $(SIM) && urg -full64 -dir $(SIM)/core/simv.vdb -report $(SIM)/cov_core -format both -log $(SIM)/urg_core.log
	@for e in mac core; do echo "== $$e: $(SIM)/cov_$$e/dashboard.html"; \
	    sed -n '/Total Coverage Summary/,/^$$/p' $(SIM)/cov_$$e/dashboard.txt; done

verdi:
	@d=$$(ls -d $(SIM)/$(ENV)/$(TEST)_*$(SEED) | head -1); \
	cd $$d && verdi -ssf waves.fsdb -dbdir $(SIM)/$(ENV)/simv.daidir &

clean:
	rm -rf $(SIM)
