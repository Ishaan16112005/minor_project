// ---------------------------------------------------------------------------
// MAC test library (included in mac_pkg)
// ---------------------------------------------------------------------------

class mac_base_test extends uvm_test;
  `uvm_component_utils(mac_base_test)
  mac_env        env;
  virtual mac_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = mac_env::type_id::create("env", this);
    if (!uvm_config_db#(virtual mac_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "mac_if not set")
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    if (uvm_report_enabled(UVM_HIGH)) uvm_top.print_topology();
  endfunction

  task apply_reset(int cycles = 5);
    vif.rst_n <= 1'b0;
    repeat (cycles) @(posedge vif.clk);
    @(negedge vif.clk);
    vif.rst_n <= 1'b1;
  endtask

  task reset_phase(uvm_phase phase);
    phase.raise_objection(this);
    apply_reset();
    phase.drop_objection(this);
  endtask

  // tests override this
  virtual task run_body();
  endtask

  task main_phase(uvm_phase phase);
    phase.raise_objection(this);
    run_body();
    repeat (20) @(posedge vif.clk);
    phase.drop_objection(this);
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    int errs = rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL);
    if (errs == 0) `uvm_info("RESULT", "*** TEST PASSED ***", UVM_NONE)
    else           `uvm_info("RESULT", $sformatf("*** TEST FAILED (%0d errors) ***", errs), UVM_NONE)
  endfunction
endclass

class mac_smoke_test extends mac_base_test;
  `uvm_component_utils(mac_smoke_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_smoke_seq s = mac_smoke_seq::type_id::create("s");
    s.start(env.agt.sqr);
  endtask
endclass

class mac_rand_test extends mac_base_test;
  `uvm_component_utils(mac_rand_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_rand_seq     s = mac_rand_seq::type_id::create("s");
    mac_raw_rand_seq r = mac_raw_rand_seq::type_id::create("r");
    s.n_iter = 80;
    s.start(env.agt.sqr);
    r.start(env.agt.sqr);
  endtask
endclass

class mac_corner_test extends mac_base_test;
  `uvm_component_utils(mac_corner_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_corner_seq s = mac_corner_seq::type_id::create("s");
    s.start(env.agt.sqr);
  endtask
endclass

class mac_accum_test extends mac_base_test;
  `uvm_component_utils(mac_accum_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_accum_seq s = mac_accum_seq::type_id::create("s");
    s.start(env.agt.sqr);
  endtask
endclass

class mac_busy_cmd_test extends mac_base_test;
  `uvm_component_utils(mac_busy_cmd_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_busy_cmd_seq s = mac_busy_cmd_seq::type_id::create("s");
    s.start(env.agt.sqr);
  endtask
endclass

// Asynchronous resets at random points (including mid-computation) while
// random traffic runs. The monitor resets the reference model.
class mac_reset_test extends mac_base_test;
  `uvm_component_utils(mac_reset_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_body();
    mac_rand_seq s = mac_rand_seq::type_id::create("s");
    s.n_iter = 60;
    fork
      s.start(env.agt.sqr);
      repeat (4) begin
        repeat ($urandom_range(40, 300)) @(posedge vif.clk);
        #($urandom_range(1, 9));                // asynchronous assertion
        `uvm_info("RST", "asserting asynchronous reset", UVM_LOW)
        vif.rst_n <= 1'b0;
        repeat ($urandom_range(2, 5)) @(posedge vif.clk);
        @(negedge vif.clk);
        vif.rst_n <= 1'b1;
      end
    join
  endtask
endclass
