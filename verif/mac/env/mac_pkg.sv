// ---------------------------------------------------------------------------
// mac_pkg: block-level UVM environment for mac_unit_top
// ---------------------------------------------------------------------------
`include "uvm_macros.svh"

package mac_pkg;
  import uvm_pkg::*;
  import rv_pkg::*;

  // =========================================================================
  // Sequence item
  // =========================================================================
  class mac_item extends uvm_sequence_item;
    typedef enum {CMD, RESET} kind_e;

    kind_e                 kind = CMD;
    rand mac_op_e          op;
    rand logic [31:0]      data;
    rand logic [11:0]      imm;
    rand int unsigned      wait_cycles;    // idle cycles before the command
    rand bit               ignore_ready;   // illegal use: pulse valid for 1 cycle even if busy

    // filled in by driver / monitor
    logic [31:0]           rdata;
    bit                    accepted;       // valid && ready at the sampling edge
    bit                    busy;           // busy_o seen at the sampling edge
    longint                cycle;          // monitor cycle stamp

    constraint c_op {
      op dist {MAC_LDW := 30, MAC_LDA := 15, MAC_CFG := 8, MAC_GO := 10,
               MAC_RDR := 15, MAC_STAT := 8, MAC_RSV6 := 1, MAC_RSV7 := 1};
    }
    constraint c_wait   { wait_cycles dist {0 := 70, [1:3] := 20, [4:12] := 10}; }
    constraint c_ignore { soft ignore_ready == 1'b0; }

    `uvm_object_utils_begin(mac_item)
      `uvm_field_enum(kind_e, kind, UVM_ALL_ON)
      `uvm_field_enum(mac_op_e, op, UVM_ALL_ON)
      `uvm_field_int(data, UVM_ALL_ON | UVM_HEX)
      `uvm_field_int(imm, UVM_ALL_ON | UVM_HEX)
      `uvm_field_int(rdata, UVM_ALL_ON | UVM_HEX)
      `uvm_field_int(accepted, UVM_ALL_ON)
      `uvm_field_int(cycle, UVM_ALL_ON | UVM_DEC)
    `uvm_object_utils_end

    function new(string name = "mac_item");
      super.new(name);
    endfunction

    // decoded immediate fields
    function int row();      return imm[10:9]; endfunction
    function int col();      return imm[7:6];  endfunction
    function int ldw_byte(); return imm[5:4];  endfunction
    function int lda_byte(); return imm[8:7];  endfunction
    function logic signed [7:0] ldw_val(); return data[ldw_byte()*8 +: 8]; endfunction
    function logic signed [7:0] lda_val(); return data[lda_byte()*8 +: 8]; endfunction

    function string convert2string();
      if (kind == RESET) return "RESET";
      return $sformatf("@%0d %-8s data=%08h imm=%03h rdata=%08h acc=%0b busy=%0b",
                       cycle, op.name(), data, imm, rdata, accepted, busy);
    endfunction
  endclass

  typedef uvm_sequencer #(mac_item) mac_sequencer;

  // =========================================================================
  // Driver
  // =========================================================================
  class mac_driver extends uvm_driver #(mac_item);
    `uvm_component_utils(mac_driver)
    virtual mac_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual mac_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "mac_if not set")
    endfunction

    task run_phase(uvm_phase phase);
      forever begin
        seq_item_port.try_next_item(req);
        if (req == null) begin
          vif.drv_cb.valid <= 1'b0;                     // bus idle
          @(vif.drv_cb);
          continue;
        end
        drive(req);
        seq_item_port.item_done();
      end
    endtask

    // Exactly one clocking-block drive of 'valid' per cycle.
    task drive(mac_item t);
      if (t.wait_cycles > 0) begin
        vif.drv_cb.valid <= 1'b0;
        repeat (t.wait_cycles) @(vif.drv_cb);
      end
      vif.drv_cb.valid <= 1'b1;
      vif.drv_cb.op    <= t.op;
      vif.drv_cb.data  <= t.data;
      vif.drv_cb.imm   <= t.imm;
      @(vif.drv_cb);
      // MAC.STAT is a pure read that the core issues even while busy, so it
      // never waits. Every other command is held until the controller is ready.
      if (!(t.ignore_ready || t.op == MAC_STAT))
        while (!vif.drv_cb.ready) @(vif.drv_cb);
      t.rdata    = vif.drv_cb.rdata;
      t.accepted = vif.drv_cb.ready;
      t.busy     = vif.drv_cb.busy;
    endtask
  endclass

  // =========================================================================
  // Monitor
  // =========================================================================
  class mac_monitor extends uvm_monitor;
    `uvm_component_utils(mac_monitor)
    virtual mac_if vif;
    uvm_analysis_port #(mac_item) ap;
    longint cycle;

    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual mac_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "mac_if not set")
    endfunction

    task run_phase(uvm_phase phase);
      bit in_reset = 1'b0;
      forever begin
        @(vif.mon_cb);
        cycle++;
        if (vif.mon_cb.rst_n !== 1'b1) begin
          if (!in_reset) begin
            mac_item r = mac_item::type_id::create("rst");
            r.kind  = mac_item::RESET;
            r.cycle = cycle;
            ap.write(r);
          end
          in_reset = 1'b1;
          continue;
        end
        in_reset = 1'b0;
        if (vif.mon_cb.valid === 1'b1) begin
          mac_item t = mac_item::type_id::create("mon");
          t.op       = mac_op_e'(vif.mon_cb.op);
          t.data     = vif.mon_cb.data;
          t.imm      = vif.mon_cb.imm;
          t.rdata    = vif.mon_cb.rdata;
          t.accepted = vif.mon_cb.ready;
          t.busy     = vif.mon_cb.busy;
          t.cycle    = cycle;
          `uvm_info("MON", t.convert2string(), UVM_HIGH)
          ap.write(t);
        end
      end
    endtask
  endclass

  // =========================================================================
  // Agent
  // =========================================================================
  class mac_agent extends uvm_agent;
    `uvm_component_utils(mac_agent)
    mac_sequencer sqr;
    mac_driver    drv;
    mac_monitor   mon;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mon = mac_monitor::type_id::create("mon", this);
      if (get_is_active() == UVM_ACTIVE) begin
        sqr = mac_sequencer::type_id::create("sqr", this);
        drv = mac_driver::type_id::create("drv", this);
      end
    endfunction

    function void connect_phase(uvm_phase phase);
      if (get_is_active() == UVM_ACTIVE)
        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
  endclass

  // =========================================================================
  // Reference model (architectural state of the accelerator)
  // =========================================================================
  class mac_ref_model extends uvm_object;
    `uvm_object_utils(mac_ref_model)
    logic signed [7:0]  w [4][4];
    logic signed [7:0]  x [4];
    logic signed [31:0] y [4];
    bit                 clear;
    bit                 ever_go;
    longint             go_cycle;

    function new(string name = "mac_ref_model");
      super.new(name);
      reset();
    endfunction

    function void reset();
      foreach (w[r, c]) w[r][c] = '0;
      foreach (x[r]) x[r] = '0;
      foreach (y[c]) y[c] = '0;
      clear    = 1'b1;                    // reset value of clear_acc
      ever_go  = 1'b0;
      go_cycle = -100;
    endfunction

    // apply an accepted command; returns the expected read data
    function logic [31:0] apply(mac_op_e op, logic [31:0] data, logic [11:0] imm, longint cyc);
      int r = imm[10:9];
      logic [31:0] exp = 'x;
      case (op)
        MAC_LDW:  w[r][imm[7:6]] = data[imm[5:4]*8 +: 8];
        MAC_LDA:  x[r]           = data[imm[8:7]*8 +: 8];
        MAC_CFG:  clear          = imm[9];
        MAC_GO: begin
          mac_compute(w, x, clear, y);
          clear    = 1'b0;                // later GOs accumulate until CFG
          ever_go  = 1'b1;
          go_cycle = cyc;
        end
        MAC_RDR:  exp = y[r];
        MAC_STAT: exp = stat(cyc);
        default: ;                         // reserved encodings are ignored
      endcase
      return exp;
    endfunction

    function bit busy_at(longint cyc);
      return ever_go && (cyc - go_cycle >= 1) && (cyc - go_cycle <= MAC_BUSY_CYCLES);
    endfunction

    function logic [31:0] stat(longint cyc);
      bit b = busy_at(cyc);
      bit d = ever_go && !b && (cyc - go_cycle > MAC_BUSY_CYCLES);
      return {30'd0, d, b};
    endfunction
  endclass

  // =========================================================================
  // Scoreboard
  // =========================================================================
  class mac_scoreboard extends uvm_subscriber #(mac_item);
    `uvm_component_utils(mac_scoreboard)
    mac_ref_model model;
    int n_cmds, n_rdr, n_stat, n_go, n_ignored, n_err;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      model = mac_ref_model::type_id::create("model");
    endfunction

    function void write(mac_item t);
      logic [31:0] exp;
      if (t.kind == mac_item::RESET) begin
        `uvm_info("SB", $sformatf("reset seen at cycle %0d, model reset", t.cycle), UVM_MEDIUM)
        model.reset();
        return;
      end
      // the busy flag must match the model at every observed command
      if (t.busy !== model.busy_at(t.cycle)) begin
        n_err++;
        `uvm_error("SB_BUSY", $sformatf("busy=%0b, model expects %0b  (%s)",
                   t.busy, model.busy_at(t.cycle), t.convert2string()))
      end
      if (!t.accepted && t.op != MAC_STAT) begin
        n_ignored++;                       // command presented while busy: must have no effect
        return;
      end
      n_cmds++;
      exp = model.apply(t.op, t.data, t.imm, t.cycle);
      case (t.op)
        MAC_GO:  n_go++;
        MAC_RDR: begin
          n_rdr++;
          if (t.rdata !== exp) begin
            n_err++;
            `uvm_error("SB_RDR", $sformatf("Y[%0d] = %0d (0x%08h), expected %0d (0x%08h)  (%s)",
                       t.row(), $signed(t.rdata), t.rdata, $signed(exp), exp, t.convert2string()))
          end else
            `uvm_info("SB_RDR", $sformatf("Y[%0d] = %0d OK", t.row(), $signed(t.rdata)), UVM_HIGH)
        end
        MAC_STAT: begin
          n_stat++;
          if (t.rdata !== exp) begin
            n_err++;
            `uvm_error("SB_STAT", $sformatf("STAT = %b, expected %b  (%s)",
                       t.rdata[1:0], exp[1:0], t.convert2string()))
          end
        end
        default: ;
      endcase
    endfunction

    function void report_phase(uvm_phase phase);
      `uvm_info("SB", $sformatf("commands=%0d GO=%0d RDR checked=%0d STAT checked=%0d ignored-while-busy=%0d errors=%0d",
                n_cmds, n_go, n_rdr, n_stat, n_ignored, n_err), UVM_NONE)
      if (n_rdr == 0)
        `uvm_error("SB", "no MAC.RDR was checked: the test did not check anything")
    endfunction
  endclass

  // =========================================================================
  // Functional coverage
  // =========================================================================
  class mac_coverage extends uvm_subscriber #(mac_item);
    `uvm_component_utils(mac_coverage)

    mac_op_e      prev_op = MAC_STAT;
    bit           clear_state = 1'b1;
    longint       last_go = -1000;
    mac_item      tr;
    int           go_gap;
    logic signed [7:0] val;
    bit [1:0]     f_row, f_col, f_byte;   // 2-bit copies so coverpoints get exactly 4 bins

    covergroup cg_cmd;
      cp_op:   coverpoint tr.op;
      cp_prev: coverpoint prev_op;
      cp_busy: coverpoint tr.busy;
      x_op_prev: cross cp_op, cp_prev;
      x_op_busy: cross cp_op, cp_busy {
        // RDR/LDW/... while busy is only seen as a not-yet-accepted command
        ignore_bins rsv = binsof(cp_op) intersect {MAC_RSV6, MAC_RSV7};
      }
    endgroup

    covergroup cg_ldw;
      cp_row:  coverpoint f_row;
      cp_col:  coverpoint f_col;
      cp_byte: coverpoint f_byte;
      cp_val:  coverpoint val {
        bins min = {-128}; bins m1 = {-1}; bins zero = {0}; bins one = {1}; bins max = {127};
        bins neg = {[-127:-2]}; bins pos = {[2:126]};
      }
      x_pos:      cross cp_row, cp_col;
      x_pos_byte: cross cp_row, cp_col, cp_byte;
    endgroup

    covergroup cg_lda;
      cp_row:  coverpoint f_row;
      cp_byte: coverpoint f_byte;
      cp_val:  coverpoint val {
        bins min = {-128}; bins m1 = {-1}; bins zero = {0}; bins one = {1}; bins max = {127};
        bins neg = {[-127:-2]}; bins pos = {[2:126]};
      }
      x_row_byte: cross cp_row, cp_byte;
      x_row_val:  cross cp_row, cp_val;
    endgroup

    covergroup cg_go;
      cp_clear: coverpoint clear_state;
      cp_gap:   coverpoint go_gap {
        bins back_to_back = {[MAC_BUSY_CYCLES+1 : MAC_BUSY_CYCLES+1]};
        bins near         = {[MAC_BUSY_CYCLES+2 : 20]};
        bins far          = {[21 : $]};
      }
      x_clear_gap: cross cp_clear, cp_gap;
    endgroup

    covergroup cg_read;
      cp_rdr_col: coverpoint f_row iff (tr.op == MAC_RDR);
      cp_rdr_sign: coverpoint $signed(tr.rdata) iff (tr.op == MAC_RDR) {
        bins neg = {[$:-1]}; bins zero = {0}; bins pos = {[1:$]};
        bins big_pos = {[32768:$]}; bins big_neg = {[$:-32769]};
      }
      cp_stat: coverpoint tr.rdata[1:0] iff (tr.op == MAC_STAT) {
        bins idle = {2'b00}; bins busy = {2'b01}; bins done = {2'b10};
        illegal_bins both = {2'b11};
      }
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      cg_cmd  = new();
      cg_ldw  = new();
      cg_lda  = new();
      cg_go   = new();
      cg_read = new();
    endfunction

    function void write(mac_item t);
      if (t.kind == mac_item::RESET) begin
        clear_state = 1'b1;
        return;
      end
      tr     = t;
      f_row  = t.imm[10:9];
      f_col  = t.imm[7:6];
      f_byte = (t.op == MAC_LDA) ? t.imm[8:7] : t.imm[5:4];
      cg_cmd.sample();
      if (!t.accepted && t.op != MAC_STAT) return;
      case (t.op)
        MAC_LDW: begin val = t.ldw_val(); cg_ldw.sample(); end
        MAC_LDA: begin val = t.lda_val(); cg_lda.sample(); end
        MAC_CFG: clear_state = t.imm[9];
        MAC_GO: begin
          go_gap = int'(t.cycle - last_go);
          cg_go.sample();
          last_go = t.cycle;
          clear_state = 1'b0;
        end
        MAC_RDR, MAC_STAT: cg_read.sample();
        default: ;
      endcase
      prev_op = t.op;
    endfunction
  endclass

  // =========================================================================
  // Environment
  // =========================================================================
  class mac_env extends uvm_env;
    `uvm_component_utils(mac_env)
    mac_agent      agt;
    mac_scoreboard sb;
    mac_coverage   cov;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agt = mac_agent::type_id::create("agt", this);
      sb  = mac_scoreboard::type_id::create("sb", this);
      cov = mac_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      agt.mon.ap.connect(sb.analysis_export);
      agt.mon.ap.connect(cov.analysis_export);
    endfunction
  endclass

  `include "mac_seq_lib.sv"
  `include "mac_test_lib.sv"

endpackage
