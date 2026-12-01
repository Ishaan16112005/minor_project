// ---------------------------------------------------------------------------
// Core test library (included in core_pkg)
//
// Common plusargs:
//   +HEX=<file>       program image (core_hex_test)
//   +IWAIT=<pct>      instruction-port wait states     +DWAIT=<pct>  data-port wait states
//   +IRQ              random interrupt pulses           +MAX_CYCLES=<n>
// ---------------------------------------------------------------------------

class core_base_test extends uvm_test;
  `uvm_component_utils(core_base_test)
  core_env       env;
  core_cfg       cfg;
  virtual sys_if sys_vif;
  bit            use_irq;
  int unsigned   irq_min_gap = 40, irq_max_gap = 400;

  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  // tests override to change knobs
  virtual function void configure();
  endfunction

  function void build_phase(uvm_phase phase);
    int v;
    super.build_phase(phase);
    cfg = core_cfg::type_id::create("cfg");
    configure();
    if ($value$plusargs("IWAIT=%d", v))      cfg.i_wait_pct = v;
    if ($value$plusargs("DWAIT=%d", v))      cfg.d_wait_pct = v;
    if ($value$plusargs("MAX_CYCLES=%d", v)) cfg.max_cycles = v;
    if ($test$plusargs("IRQ"))               use_irq = 1'b1;
    uvm_config_db#(core_cfg)::set(this, "env", "cfg", cfg);
    env = core_env::type_id::create("env", this);
    if (!uvm_config_db#(virtual sys_if)::get(this, "", "sys_vif", sys_vif))
      `uvm_fatal("NOVIF", "sys_if not set")
  endfunction

  // program loading (before reset is released)
  virtual function void load_program();
    string hex;
    if (!$value$plusargs("HEX=%s", hex))
      `uvm_fatal("HEX", "this test needs +HEX=<program image>")
    env.mem.load_hex(hex);
  endfunction

  function void start_of_simulation_phase(uvm_phase phase);
    load_program();
    `uvm_info("CFG", $sformatf("i_wait=%0d%% d_wait=%0d%% irq=%0b pc_base=%08h isr_base=%08h",
              cfg.i_wait_pct, cfg.d_wait_pct, use_irq, cfg.pc_base, cfg.isr_base), UVM_LOW)
  endfunction

  task apply_reset(int cycles = 5);
    sys_vif.rst_n <= 1'b0;
    repeat (cycles) @(posedge sys_vif.clk);
    @(negedge sys_vif.clk);
    sys_vif.rst_n <= 1'b1;
  endtask

  task reset_phase(uvm_phase phase);
    phase.raise_objection(this);
    sys_vif.pc_base  = cfg.pc_base;
    sys_vif.isr_base = cfg.isr_base;
    apply_reset();
    phase.drop_objection(this);
  endtask

  // extra stimulus running alongside the program (reset injection etc.)
  virtual task side_stimulus();
  endtask

  task main_phase(uvm_phase phase);
    phase.raise_objection(this);
    if (use_irq) begin
      irq_rand_seq s = irq_rand_seq::type_id::create("irq_seq");
      s.min_gap = irq_min_gap;
      s.max_gap = irq_max_gap;
      fork s.start(env.irq.sqr); join_none
    end
    fork side_stimulus(); join_none
    fork
      env.status.tohost_ev.wait_trigger();
      begin
        repeat (cfg.max_cycles) @(posedge sys_vif.clk);
        `uvm_error("TIMEOUT", $sformatf("program did not write TOHOST within %0d cycles", cfg.max_cycles))
      end
    join_any
    disable fork;
    repeat (30) @(posedge sys_vif.clk);          // drain the pipeline
    phase.drop_objection(this);
  endtask

  function void check_phase(uvm_phase phase);
    if (env.status.tohost_seen && env.status.tohost_val !== 32'd1)
      `uvm_error("PROGRAM", $sformatf("program reported failure: TOHOST = 0x%08h (failing check #%0d)",
                 env.status.tohost_val, env.status.tohost_val >> 1))
  endfunction

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    int errs = rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL);
    if (errs == 0) `uvm_info("RESULT", "*** TEST PASSED ***", UVM_NONE)
    else           `uvm_info("RESULT", $sformatf("*** TEST FAILED (%0d errors) ***", errs), UVM_NONE)
  endfunction
endclass

// Runs a pre-assembled program (+HEX=...). Use +IRQ/+IWAIT/+DWAIT as needed.
class core_hex_test extends core_base_test;
  `uvm_component_utils(core_hex_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass

// ---------------- random-program tests ----------------
class core_rand_test extends core_base_test;
  `uvm_component_utils(core_rand_test)
  rv_rand_program prog;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  virtual function void shape(rv_rand_program p);
  endfunction

  function void load_program();
    prog = rv_rand_program::type_id::create("prog");
    shape(prog);
    prog.write_to(env.mem, cfg.pc_base, cfg.isr_base);
  endfunction
endclass

class core_rand_waitstate_test extends core_rand_test;
  `uvm_component_utils(core_rand_waitstate_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void configure();
    cfg.i_wait_pct = 25;
    cfg.d_wait_pct = 25;
  endfunction
endclass

class core_mac_stress_test extends core_rand_test;
  `uvm_component_utils(core_mac_stress_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void configure();
    cfg.i_wait_pct = 10;
    cfg.d_wait_pct = 10;
  endfunction
  function void shape(rv_rand_program p);
    p.w_mac = 45;
    p.w_vpu = 15;
    p.w_branch = 4;
  endfunction
endclass

class core_irq_test extends core_rand_test;
  `uvm_component_utils(core_irq_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void configure();
    use_irq        = 1'b1;
    irq_min_gap    = 20;
    irq_max_gap    = 150;
    cfg.i_wait_pct = 10;
    cfg.d_wait_pct = 10;
  endfunction
  function void shape(rv_rand_program p);
    p.gen_isr = 1'b1;
    p.n_isr   = $urandom_range(10, 60);
  endfunction
endclass

// Dense interrupts: irq pulses arrive while the ISR (hart 1) is still running,
// around branches, stalls and MAC computations.
class core_irq_dense_test extends core_irq_test;
  `uvm_component_utils(core_irq_dense_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void configure();
    super.configure();
    irq_min_gap    = 2;
    irq_max_gap    = 40;
    cfg.i_wait_pct = 20;
    cfg.d_wait_pct = 20;
  endfunction
  function void shape(rv_rand_program p);
    super.shape(p);
    p.w_mac = 20;
  endfunction
endclass

// Asynchronous reset in the middle of a random program; the program restarts
// from pc_base and must still complete (registers and memory are not reset).
class core_reset_test extends core_rand_test;
  `uvm_component_utils(core_reset_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void configure();
    cfg.i_wait_pct = 10;
    cfg.d_wait_pct = 10;
  endfunction
  function void shape(rv_rand_program p);
    p.gen_isr = 1'b1;                      // irq is held across one reset release
  endfunction
  task side_stimulus();
    repeat (2) begin
      repeat ($urandom_range(100, 500)) @(posedge sys_vif.clk);
      if (env.status.tohost_seen) return;
      #($urandom_range(1, 9));
      `uvm_info("RST", "asserting asynchronous reset mid-program", UVM_LOW)
      sys_vif.rst_n <= 1'b0;
      sys_vif.irq   <= 1'b1;               // interrupt pending while coming out of reset
      repeat ($urandom_range(2, 6)) @(posedge sys_vif.clk);
      @(negedge sys_vif.clk);
      sys_vif.rst_n <= 1'b1;
      repeat ($urandom_range(1, 3)) @(posedge sys_vif.clk);
      sys_vif.irq   <= 1'b0;
    end
  endtask
endclass
