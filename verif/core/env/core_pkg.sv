// ---------------------------------------------------------------------------
// core_pkg: system-level UVM environment for hart_core_top
//   (RV32I core + 4x4 MAC accelerator + VPU, two banked harts)
//
//   imem agent  - reactive instruction memory (zero-latency read, random wait states)
//   dmem agent  - reactive data memory (zero-latency read, write at edge, wait states,
//                 TOHOST end-of-test detection)
//   irq agent   - interrupt pulses
//   rvfi mon    - retirement trace -> scoreboard (lock-step ISS) and coverage
// ---------------------------------------------------------------------------
`include "uvm_macros.svh"

package core_pkg;
  import uvm_pkg::*;
  import rv_pkg::*;
  import mac_pkg::mac_ref_model;

  localparam logic [31:0] TOHOST = 32'h0000_FFF0;

  // =========================================================================
  // Configuration and shared status
  // =========================================================================
  class core_cfg extends uvm_object;
    `uvm_object_utils(core_cfg)
    int unsigned i_wait_pct    = 0;      // % of cycles with i_ahb_ready_i low
    int unsigned d_wait_pct    = 0;      // % of cycles with d_ahb_ready_i low
    int unsigned max_cycles    = 200_000;
    logic [31:0] pc_base       = 32'h0000_0000;
    logic [31:0] isr_base      = 32'h0000_2000;
    function new(string name = "core_cfg"); super.new(name); endfunction
  endclass

  class core_status extends uvm_object;
    `uvm_object_utils(core_status)
    bit          tohost_seen;
    logic [31:0] tohost_val;
    uvm_event    tohost_ev = new("tohost_ev");
    function new(string name = "core_status"); super.new(name); endfunction
  endclass

  // =========================================================================
  // Sparse memory model (word addressed, byte enables)
  // =========================================================================
  class mem_model extends uvm_object;
    `uvm_object_utils(mem_model)
    logic [31:0] m [logic [29:0]];
    bit          written [logic [29:0]];
    uvm_event    changed = new("changed");

    function new(string name = "mem_model"); super.new(name); endfunction

    function logic [31:0] read(logic [31:0] addr);
      if ($isunknown(addr)) return 'x;
      return m.exists(addr[31:2]) ? m[addr[31:2]] : 32'd0;
    endfunction

    function void write(logic [31:0] addr, logic [31:0] data, logic [3:0] mask = 4'hF,
                        bit track = 1'b1);
      logic [31:0] w = read(addr);
      for (int b = 0; b < 4; b++) if (mask[b]) w[b*8 +: 8] = data[b*8 +: 8];
      m[addr[31:2]] = w;
      if (track) written[addr[31:2]] = 1'b1;
      changed.trigger();
    endfunction

    function void clear();
      m.delete();
      written.delete();
    endfunction

    function void copy_from(mem_model src);
      m       = src.m;
      written = src.written;
    endfunction

    // file format: "<byte address hex> <word hex>" per line
    function void load_hex(string fname);
      int fd = $fopen(fname, "r");
      logic [31:0] a, d;
      int n = 0;
      if (fd == 0) `uvm_fatal("MEM", $sformatf("cannot open program image '%s'", fname))
      while ($fscanf(fd, "%h %h", a, d) == 2) begin
        write(a, d, 4'hF, 1'b0);
        n++;
      end
      $fclose(fd);
      `uvm_info("MEM", $sformatf("loaded %0d words from %s", n, fname), UVM_LOW)
    endfunction
  endclass

  // =========================================================================
  // Instruction memory agent (reactive slave)
  // =========================================================================
  class imem_driver extends uvm_driver #(uvm_sequence_item);
    `uvm_component_utils(imem_driver)
    virtual imem_if vif;
    mem_model       mem;
    core_cfg        cfg;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction

    task run_phase(uvm_phase phase);
      fork
        // zero-latency read: follow every change of the PC
        forever begin
          vif.instr = mem.read(vif.pc);
          @(vif.pc or vif.rst_n);
        end
        // wait-state generator
        forever begin
          @(vif.drv_cb);
          vif.drv_cb.ready <= ($urandom_range(99) >= cfg.i_wait_pct);
        end
      join
    endtask
  endclass

  class imem_agent extends uvm_agent;
    `uvm_component_utils(imem_agent)
    imem_driver drv;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      drv = imem_driver::type_id::create("drv", this);
    endfunction
  endclass

  // =========================================================================
  // Data memory agent (reactive slave + monitor)
  // =========================================================================
  class dmem_item extends uvm_sequence_item;
    `uvm_object_utils(dmem_item)
    bit          is_write;
    logic [31:0] addr, data;
    logic [3:0]  mask;
    function new(string name = "dmem_item"); super.new(name); endfunction
    function string convert2string();
      return $sformatf("%s addr=%08h data=%08h mask=%b", is_write ? "WR" : "RD", addr, data, mask);
    endfunction
  endclass

  class dmem_driver extends uvm_driver #(uvm_sequence_item);
    `uvm_component_utils(dmem_driver)
    virtual dmem_if vif;
    mem_model       mem;
    core_cfg        cfg;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction

    task run_phase(uvm_phase phase);
      fork
        // zero-latency read
        forever begin
          vif.rdata = mem.read(vif.addr);
          fork
            @(vif.addr or vif.ren);
            mem.changed.wait_trigger();
          join_any
          disable fork;
        end
        // writes commit at the clock edge (values sampled just before it)
        forever begin
          @(vif.mon_cb);
          if (vif.mon_cb.rst_n === 1'b1 && vif.mon_cb.wen === 1'b1 && vif.mon_cb.ready === 1'b1)
            mem.write(vif.mon_cb.addr, vif.mon_cb.wdata, vif.mon_cb.mask);
        end
        // wait-state generator
        forever begin
          @(vif.drv_cb);
          vif.drv_cb.ready <= ($urandom_range(99) >= cfg.d_wait_pct);
        end
      join
    endtask
  endclass

  class dmem_monitor extends uvm_monitor;
    `uvm_component_utils(dmem_monitor)
    virtual dmem_if vif;
    core_status     status;
    uvm_analysis_port #(dmem_item) ap;
    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    task run_phase(uvm_phase phase);
      forever begin
        @(vif.mon_cb);
        if (vif.mon_cb.rst_n !== 1'b1 || vif.mon_cb.ready !== 1'b1) continue;
        if (vif.mon_cb.wen === 1'b1 || vif.mon_cb.ren === 1'b1) begin
          dmem_item t = dmem_item::type_id::create("t");
          t.is_write = vif.mon_cb.wen;
          t.addr     = vif.mon_cb.addr;
          t.mask     = vif.mon_cb.mask;
          t.data     = t.is_write ? vif.mon_cb.wdata : vif.mon_cb.rdata;
          ap.write(t);
          if (t.is_write && t.addr == TOHOST && !status.tohost_seen) begin
            status.tohost_seen = 1'b1;
            status.tohost_val  = t.data;
            `uvm_info("TOHOST", $sformatf("program wrote 0x%08h to TOHOST", t.data), UVM_LOW)
            status.tohost_ev.trigger();
          end
        end
      end
    endtask
  endclass

  class dmem_agent extends uvm_agent;
    `uvm_component_utils(dmem_agent)
    dmem_driver  drv;
    dmem_monitor mon;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      drv = dmem_driver::type_id::create("drv", this);
      mon = dmem_monitor::type_id::create("mon", this);
    endfunction
  endclass

  // =========================================================================
  // Interrupt agent
  // =========================================================================
  class irq_item extends uvm_sequence_item;
    `uvm_object_utils(irq_item)
    rand int unsigned delay;      // cycles before the pulse
    rand int unsigned width;      // pulse width in cycles
    constraint c_d { delay inside {[20:400]}; }
    constraint c_w { width dist {1 := 8, [2:4] := 2}; }
    function new(string name = "irq_item"); super.new(name); endfunction
  endclass

  typedef uvm_sequencer #(irq_item) irq_sequencer;

  class irq_driver extends uvm_driver #(irq_item);
    `uvm_component_utils(irq_driver)
    virtual sys_if vif;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    task run_phase(uvm_phase phase);
      forever begin
        seq_item_port.get_next_item(req);
        repeat (req.delay) @(vif.drv_cb);
        vif.drv_cb.irq <= 1'b1;
        repeat (req.width) @(vif.drv_cb);
        vif.drv_cb.irq <= 1'b0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class irq_agent extends uvm_agent;
    `uvm_component_utils(irq_agent)
    irq_sequencer sqr;
    irq_driver    drv;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      sqr = irq_sequencer::type_id::create("sqr", this);
      drv = irq_driver::type_id::create("drv", this);
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
  endclass

  // =========================================================================
  // RVFI retirement monitor
  // =========================================================================
  class retire_item extends uvm_sequence_item;
    `uvm_object_utils(retire_item)
    bit          is_reset;           // reset released: resynchronise the model
    logic        hart;
    logic [31:0] insn, pc_rdata, pc_wdata, rs1_rdata, rs2_rdata, rd_wdata;
    logic [31:0] mem_addr, mem_rdata, mem_wdata;
    logic [4:0]  rs1_addr, rs2_addr, rd_addr;
    logic        rd_wen;
    logic [3:0]  mem_wmask;
    longint      order;
    function new(string name = "retire_item"); super.new(name); endfunction
    function string convert2string();
      if (is_reset) return "RESET";
      return $sformatf("#%0d h%0d pc=%08h %08h %-28s rd=x%0d%s%08h mem=%08h/%b/%08h",
                       order, hart, pc_rdata, insn, disasm(insn), rd_addr,
                       rd_wen ? "<=" : "  ", rd_wdata, mem_addr, mem_wmask, mem_wdata);
    endfunction
  endclass

  class rvfi_monitor extends uvm_monitor;
    `uvm_component_utils(rvfi_monitor)
    virtual rvfi_if vif;
    uvm_analysis_port #(retire_item) ap;
    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    task run_phase(uvm_phase phase);
      logic prev_rst = 1'b0;
      forever begin
        @(vif.mon_cb);
        if (vif.mon_cb.rst_n === 1'b1 && prev_rst !== 1'b1) begin
          retire_item r = retire_item::type_id::create("rst");
          r.is_reset = 1'b1;
          ap.write(r);
        end
        prev_rst = vif.mon_cb.rst_n;
        // Pipeline bubbles created by flush_fd travel down the RVFI pipe as
        // "valid" all-zero instructions (see docs/verif_report.md); skip them.
        if (vif.mon_cb.rst_n === 1'b1 && vif.mon_cb.valid === 1'b1 && vif.mon_cb.insn !== 32'd0) begin
          retire_item r = retire_item::type_id::create("r");
          r.hart      = vif.mon_cb.hart;
          r.order     = vif.mon_cb.order;
          r.insn      = vif.mon_cb.insn;
          r.pc_rdata  = vif.mon_cb.pc_rdata;
          r.pc_wdata  = vif.mon_cb.pc_wdata;
          r.rs1_addr  = vif.mon_cb.rs1_addr;
          r.rs2_addr  = vif.mon_cb.rs2_addr;
          r.rs1_rdata = vif.mon_cb.rs1_rdata;
          r.rs2_rdata = vif.mon_cb.rs2_rdata;
          r.rd_addr   = vif.mon_cb.rd_addr;
          r.rd_wdata  = vif.mon_cb.rd_wdata;
          r.rd_wen    = vif.mon_cb.rd_wen;
          r.mem_addr  = vif.mon_cb.mem_addr;
          r.mem_wmask = vif.mon_cb.mem_wmask;
          r.mem_rdata = vif.mon_cb.mem_rdata;
          r.mem_wdata = vif.mon_cb.mem_wdata;
          `uvm_info("RVFI", r.convert2string(), UVM_HIGH)
          ap.write(r);
        end
      end
    endtask
  endclass

  // =========================================================================
  // Instruction-set simulator (reference model)
  // =========================================================================
  typedef struct {
    logic [31:0] pc, insn, next_pc;
    bit          wr_rd;
    logic [4:0]  rd;
    logic [31:0] rd_val;
    bit          is_load, is_store, is_mret, is_stat;
    logic [31:0] addr, wdata;
    logic [3:0]  wmask;
    bit          unsupported;
    string       why;
  } iss_result_t;

  class rv_iss extends uvm_object;
    `uvm_object_utils(rv_iss)
    logic [31:0]  x  [2][32];
    logic [31:0]  pc [2];
    logic [31:0]  pc_base, isr_base;
    mem_model     mem;
    mac_ref_model mac;
    bit           tohost_retired;

    function new(string name = "rv_iss");
      super.new(name);
      mem = mem_model::type_id::create("iss_mem");
      mac = mac_ref_model::type_id::create("iss_mac");
    endfunction

    function void reset(logic [31:0] pcb, logic [31:0] isrb);
      pc_base  = pcb;
      isr_base = isrb;
      pc[0]    = pcb;
      pc[1]    = isrb;
      mac.reset();
    endfunction

    local function void wr(ref iss_result_t e, input int h, input logic [4:0] rd, input logic [31:0] v);
      e.rd     = rd;
      e.rd_val = v;
      e.wr_rd  = (rd != 0);
      if (rd != 0) x[h][rd] = v;
    endfunction

    local function void bad(ref iss_result_t e, input string why);
      e.unsupported = 1'b1;
      e.why         = why;
    endfunction

    function iss_result_t step(int h);
      iss_result_t e;
      logic [31:0] i, a, b, imm_i, imm_s, imm_b, imm_j, r;
      logic [2:0]  f3;
      logic [6:0]  f7;
      logic [4:0]  rd, rs1, rs2;
      e.wr_rd = 0; e.is_load = 0; e.is_store = 0; e.is_mret = 0; e.is_stat = 0; e.unsupported = 0;
      e.rd = '0; e.rd_val = '0; e.addr = '0; e.wdata = '0; e.wmask = '0; e.why = "";
      i         = mem.read(pc[h]);
      e.pc      = pc[h];
      e.insn    = i;
      e.next_pc = pc[h] + 4;
      f3 = i[14:12]; f7 = i[31:25];
      rd = i[11:7]; rs1 = i[19:15]; rs2 = i[24:20];
      a  = x[h][rs1]; b = x[h][rs2];
      imm_i = {{20{i[31]}}, i[31:20]};
      imm_s = {{20{i[31]}}, i[31:25], i[11:7]};
      imm_b = {{19{i[31]}}, i[31], i[7], i[30:25], i[11:8], 1'b0};
      imm_j = {{11{i[31]}}, i[31], i[19:12], i[20], i[30:21], 1'b0};

      if (i[1:0] != 2'b11) bad(e, "compressed/illegal encoding");
      else case (i[6:0])
        OPC_LUI:   wr(e, h, rd, {i[31:12], 12'd0});
        OPC_AUIPC: wr(e, h, rd, pc[h] + {i[31:12], 12'd0});
        OPC_JAL: begin
          wr(e, h, rd, pc[h] + 4);
          e.next_pc = pc[h] + imm_j;
        end
        OPC_JALR: begin
          logic [31:0] t = (a + imm_i) & ~32'd1;
          wr(e, h, rd, pc[h] + 4);
          e.next_pc = t;
        end
        OPC_BRANCH: begin
          bit tk;
          case (f3)
            3'd0: tk = (a == b);
            3'd1: tk = (a != b);
            3'd4: tk = ($signed(a) <  $signed(b));
            3'd5: tk = ($signed(a) >= $signed(b));
            3'd6: tk = (a <  b);
            3'd7: tk = (a >= b);
            default: bad(e, "illegal branch funct3");
          endcase
          if (tk) e.next_pc = pc[h] + imm_b;
        end
        OPC_LOAD: begin
          logic [31:0] ad = a + imm_i, w, s;
          e.is_load = 1'b1;
          e.addr    = ad;
          w = mem.read(ad);
          s = w >> (8 * ad[1:0]);
          case (f3)
            3'd0: r = {{24{s[7]}}, s[7:0]};
            3'd1: r = {{16{s[15]}}, s[15:0]};
            3'd2: r = w;
            3'd4: r = {24'd0, s[7:0]};
            3'd5: r = {16'd0, s[15:0]};
            default: bad(e, "illegal load funct3");
          endcase
          if ((f3[1:0] == 2'd1 && ad[0]) || (f3 == 3'd2 && ad[1:0] != 0))
            bad(e, "misaligned load (no trap support in the core)");
          wr(e, h, rd, r);
        end
        OPC_STORE: begin
          logic [31:0] ad = a + imm_s;
          e.is_store = 1'b1;
          e.addr     = ad;
          case (f3)
            3'd0: e.wmask = 4'b0001 << ad[1:0];
            3'd1: e.wmask = 4'b0011 << {ad[1], 1'b0};
            3'd2: e.wmask = 4'b1111;
            default: bad(e, "illegal store funct3");
          endcase
          if ((f3 == 3'd1 && ad[0]) || (f3 == 3'd2 && ad[1:0] != 0))
            bad(e, "misaligned store (no trap support in the core)");
          e.wdata = b << (8 * ad[1:0]);
          for (int k = 0; k < 4; k++) if (!e.wmask[k]) e.wdata[k*8 +: 8] = 8'h00;
          if (!e.unsupported) mem.write(ad, e.wdata, e.wmask);
          if (ad == TOHOST) tohost_retired = 1'b1;
        end
        OPC_OPIMM: begin
          case (f3)
            3'd0: r = a + imm_i;
            3'd2: r = ($signed(a) < $signed(imm_i)) ? 1 : 0;
            3'd3: r = (a < imm_i) ? 1 : 0;
            3'd4: r = a ^ imm_i;
            3'd6: r = a | imm_i;
            3'd7: r = a & imm_i;
            3'd1: begin r = a << i[24:20]; if (f7 != 0) bad(e, "illegal slli"); end
            3'd5: begin
              r = (f7 == 7'h20) ? 32'($signed(a) >>> i[24:20]) : (a >> i[24:20]);
              if (f7 != 0 && f7 != 7'h20) bad(e, "illegal srli/srai");
            end
          endcase
          wr(e, h, rd, r);
        end
        OPC_OP: begin
          if (!(f7 == 0 || (f7 == 7'h20 && (f3 == 0 || f3 == 5))))
            bad(e, (f7 == 7'h01) ? "M extension is not implemented" : "illegal funct7");
          case (f3)
            3'd0: r = f7[5] ? a - b : a + b;
            3'd1: r = a << b[4:0];
            3'd2: r = ($signed(a) < $signed(b)) ? 1 : 0;
            3'd3: r = (a < b) ? 1 : 0;
            3'd4: r = a ^ b;
            3'd5: r = f7[5] ? 32'($signed(a) >>> b[4:0]) : (a >> b[4:0]);
            3'd6: r = a | b;
            3'd7: r = a & b;
          endcase
          wr(e, h, rd, r);
        end
        OPC_SYSTEM: begin
          if (i == INSN_MRET) begin
            e.is_mret = 1'b1;
            if (h == 1) e.next_pc = isr_base;      // hart 1 restarts at the ISR base next time
          end
          // ecall / ebreak / CSR: the core has no trap or CSR support, so they
          // must behave as no-ops (in particular they must not act as mret)
        end
        OPC_MAC: begin
          case (f3)
            3'd0, 3'd1, 3'd2, 3'd3: void'(mac.apply(mac_op_e'(f3), a, i[31:20], 0));
            3'd4: wr(e, h, rd, mac.y[i[30:29]]);
            3'd5: begin e.is_stat = 1'b1; e.rd = rd; e.wr_rd = (rd != 0); end
            default: bad(e, "reserved MAC funct3");
          endcase
        end
        OPC_VPU: begin
          if (f3 > 3'd3) bad(e, "reserved VPU funct3");
          wr(e, h, rd, vpu_ref(f3, a, b));
        end
        default: bad(e, "unknown opcode");
      endcase
      x[h][0] = 32'd0;
      pc[h]   = e.next_pc;
      return e;
    endfunction
  endclass

  // =========================================================================
  // Scoreboard: lock-step compare of every retired instruction against the ISS
  // =========================================================================
  class core_scoreboard extends uvm_subscriber #(retire_item);
    `uvm_component_utils(core_scoreboard)
    virtual rvfi_if vif;
    core_cfg        cfg;
    mem_model       dut_mem;
    rv_iss          iss;
    int unsigned    n_retired[2], n_err, n_resync;
    int unsigned    max_errors = 20;
    bit             expect_tohost = 1'b1;
    retire_item     history[$];                   // last few retirements, for error context

    function new(string name, uvm_component parent); super.new(name, parent); endfunction

    function void build_phase(uvm_phase phase);
      iss = rv_iss::type_id::create("iss");
    endfunction

    // ISS state := DUT architectural state (at reset release)
    function void resync();
      iss.reset(cfg.pc_base, cfg.isr_base);
      iss.mem.copy_from(dut_mem);
      for (int h = 0; h < 2; h++)
        for (int r = 0; r < 32; r++)
          iss.x[h][r] = (r == 0) ? 32'd0 : vif.reg_peek(h * 32 + r);
      n_resync++;
      `uvm_info("SB", $sformatf("reset released: ISS synchronised (pc0=%08h isr=%08h)",
                cfg.pc_base, cfg.isr_base), UVM_MEDIUM)
    endfunction

    function void fail(retire_item t, string msg);
      n_err++;
      if (n_err <= max_errors) begin
        string ctx = "";
        foreach (history[k]) ctx = {ctx, "\n      ", history[k].convert2string()};
        `uvm_error("SB_MISMATCH", $sformatf("%s\n    retired: %s\n    recent retirements:%s",
                   msg, t.convert2string(), ctx))
      end
      if (n_err == max_errors)
        `uvm_fatal("SB", $sformatf("%0d mismatches, stopping", max_errors))
    endfunction

    function void write(retire_item t);
      iss_result_t e;
      int h;
      if (t.is_reset) begin resync(); return; end
      h = t.hart;
      n_retired[h]++;

      // 1. control flow: the retired PC must be the next PC of that hart
      if (t.pc_rdata !== iss.pc[h]) begin
        fail(t, $sformatf("hart%0d PC discontinuity: retired pc %08h, ISS expected %08h (instruction lost or executed twice/wrongly)",
                          h, t.pc_rdata, iss.pc[h]));
        iss.pc[h] = t.pc_rdata;                    // follow the DUT to avoid an error cascade
      end
      e = iss.step(h);

      // 2. fetched instruction
      if (t.insn !== e.insn)
        fail(t, $sformatf("hart%0d fetched %08h at %08h, memory holds %08h", h, t.insn, e.pc, e.insn));
      if (e.unsupported)
        fail(t, $sformatf("hart%0d retired an instruction outside the supported ISA: %s", h, e.why));

      // 3. next PC (RVFI view; mret is a hart switch the RVFI does not describe)
      if (!e.is_mret && t.pc_wdata !== e.next_pc)
        fail(t, $sformatf("hart%0d next pc %08h, expected %08h", h, t.pc_wdata, e.next_pc));

      // 4. register write-back
      if (e.wr_rd) begin
        if (t.rd_wen !== 1'b1 || t.rd_addr !== e.rd)
          fail(t, $sformatf("hart%0d expected a write to x%0d", h, e.rd));
        else if (e.is_stat) begin
          logic [31:0] v = t.rd_wdata;
          if (!iss.mac.ever_go ? (v !== 32'd0) : !(v inside {32'd1, 32'd2}))
            fail(t, $sformatf("MAC.STAT returned %08h (legal: %s)", v, iss.mac.ever_go ? "1 or 2" : "0 before any GO"));
          iss.x[h][e.rd] = v;                       // timing dependent: take the DUT value
        end else if (t.rd_wdata !== e.rd_val)
          fail(t, $sformatf("hart%0d x%0d = %08h, expected %08h", h, e.rd, t.rd_wdata, e.rd_val));
      end else if (t.rd_wen === 1'b1 && t.rd_addr != 0)
        fail(t, $sformatf("hart%0d unexpected register write x%0d", h, t.rd_addr));

      // 5. memory access
      if ((e.is_load || e.is_store) && t.mem_addr !== e.addr)
        fail(t, $sformatf("memory address %08h, expected %08h", t.mem_addr, e.addr));
      if (e.is_store && (t.mem_wmask !== e.wmask || t.mem_wdata !== e.wdata))
        fail(t, $sformatf("store mask/data %b/%08h, expected %b/%08h", t.mem_wmask, t.mem_wdata, e.wmask, e.wdata));
      if (!e.is_store && t.mem_wmask !== 4'b0000)
        fail(t, $sformatf("non-store instruction wrote memory (mask %b)", t.mem_wmask));

      history.push_back(t);
      if (history.size() > 6) void'(history.pop_front());
    endfunction

    function void check_phase(uvm_phase phase);
      int n_mem = 0;
      // final memory image must match (catches stores to wrong places)
      foreach (dut_mem.written[a]) begin
        logic [31:0] ba = {a, 2'b00};
        if (dut_mem.read(ba) !== iss.mem.read(ba)) begin
          n_err++;
          if (n_mem++ < 10)
            `uvm_error("SB_MEM", $sformatf("memory[%08h] = %08h, ISS expects %08h", ba, dut_mem.read(ba), iss.mem.read(ba)))
        end
      end
      foreach (iss.mem.written[a]) begin
        logic [31:0] ba = {a, 2'b00};
        if (!dut_mem.written.exists(a) && dut_mem.read(ba) !== iss.mem.read(ba)) begin
          n_err++;
          if (n_mem++ < 10)
            `uvm_error("SB_MEM", $sformatf("memory[%08h] never written by DUT, ISS expects %08h", ba, iss.mem.read(ba)))
        end
      end
      if (n_retired[0] + n_retired[1] == 0)
        `uvm_error("SB", "no instruction retired")
      if (expect_tohost && !iss.tohost_retired)
        `uvm_error("SB", "the TOHOST store was never retired")
    endfunction

    function void report_phase(uvm_phase phase);
      `uvm_info("SB", $sformatf("retired hart0=%0d hart1=%0d, ISS mismatches=%0d, resyncs=%0d",
                n_retired[0], n_retired[1], n_err, n_resync), UVM_NONE)
    endfunction
  endclass

  // =========================================================================
  // Functional coverage
  // =========================================================================
  class core_coverage extends uvm_subscriber #(retire_item);
    `uvm_component_utils(core_coverage)
    virtual pipe_if vif;
    retire_item     tr;
    instr_e         ic;
    bit             taken;
    int signed      vin;
    logic [31:0]    vres;

    covergroup cg_retire;
      cp_instr: coverpoint ic { ignore_bins other = {I_OTHER}; }
      cp_hart:  coverpoint tr.hart;
      x_instr_hart: cross cp_instr, cp_hart;
      cp_rd0:   coverpoint (tr.rd_addr == 0) iff (tr.rd_wen);
      cp_taken: coverpoint taken iff (ic inside {I_BEQ, I_BNE, I_BLT, I_BGE, I_BLTU, I_BGEU});
      x_br_taken: cross cp_instr, cp_taken {
        ignore_bins nb = binsof(cp_instr) with (!(cp_instr inside {I_BEQ, I_BNE, I_BLT, I_BGE, I_BLTU, I_BGEU}));
      }
      cp_ld_off: coverpoint tr.mem_addr[1:0] iff (ic inside {I_LB, I_LBU});
      cp_lh_off: coverpoint tr.mem_addr[1]   iff (ic inside {I_LH, I_LHU});
      cp_sb_off: coverpoint tr.mem_addr[1:0] iff (ic == I_SB);
      cp_sh_off: coverpoint tr.mem_addr[1]   iff (ic == I_SH);
    endgroup

    covergroup cg_vpu;
      cp_op: coverpoint ic { bins relu = {I_VPU_RELU}; bins sigm = {I_VPU_SIGM};
                             bins quant = {I_VPU_QUANT}; bins tanh = {I_VPU_TANH}; }
      cp_in: coverpoint vin {
        bins le_m512 = {[$:-512]}; bins m511_m257 = {[-511:-257]}; bins m256 = {-256};
        bins m255_m1 = {[-255:-1]}; bins zero = {0}; bins p1_255 = {[1:255]}; bins p256 = {256};
        bins p257_511 = {[257:511]}; bins ge_512 = {[512:$]};
      }
      x_op_in: cross cp_op, cp_in;
      cp_quant_clamp: coverpoint $signed(vres) iff (ic == I_VPU_QUANT) {
        bins clamp_hi = {127}; bins clamp_lo = {-128}; bins in_range = {[-127:126]};
      }
    endgroup

    covergroup cg_pipe;
      cp_fwd_a:    coverpoint vif.mon_cb.fwd_a { bins none = {0}; bins mem = {1}; bins wb = {2}; }
      cp_fwd_b:    coverpoint vif.mon_cb.fwd_b { bins none = {0}; bins mem = {1}; bins wb = {2}; }
      x_fwd:       cross cp_fwd_a, cp_fwd_b;
      cp_load_use: coverpoint (vif.mon_cb.load_inst_ex && vif.mon_cb.stall_fd && vif.mon_cb.flush_de);
      cp_br_flush: coverpoint (vif.mon_cb.pc_src && !vif.mon_cb.stall_mw);
      cp_mac_stall: coverpoint vif.mon_cb.mac_stall;
      cp_i_wait:   coverpoint !vif.mon_cb.i_ready;
      cp_d_wait:   coverpoint !vif.mon_cb.d_ready;
      // (flushes are suppressed while frozen, so cross wait states with the
      //  raw branch-taken / load-in-execute conditions instead)
      cp_br_ex:    coverpoint vif.mon_cb.pc_src;
      cp_load_ex:  coverpoint vif.mon_cb.load_inst_ex;
      x_iwait_branch:   cross cp_i_wait, cp_br_ex;
      x_dwait_load:     cross cp_d_wait, cp_load_ex;
      x_macstall_dwait: cross cp_mac_stall, cp_d_wait;
      x_macstall_iwait: cross cp_mac_stall, cp_i_wait;
      cp_mac_stalled_op: coverpoint vif.mon_cb.mac_op iff (vif.mon_cb.mac_stall) {
        bins ldw = {0}; bins lda = {1}; bins cfg = {2}; bins go = {3}; bins rdr = {4};
      }
      cp_stat_busy: coverpoint (vif.mon_cb.mac_valid && vif.mon_cb.mac_op == 3'd5 && vif.mon_cb.mac_busy);
    endgroup

    covergroup cg_irq;   // sampled every cycle irq is high
      cp_state: coverpoint vif.mon_cb.hart_state { bins asleep = {0}; bins hart0 = {1}; bins hart1 = {2}; }
      cp_busy:  coverpoint vif.mon_cb.mac_busy;
      cp_br:    coverpoint vif.mon_cb.pc_src;
      cp_stall: coverpoint vif.mon_cb.stall_pc;
      // ASLEEP lasts one cycle after reset: the MAC is idle and execute is empty
      x_state_busy:  cross cp_state, cp_busy { ignore_bins asleep = binsof(cp_state.asleep) && binsof(cp_busy) intersect {1}; }
      x_state_br:    cross cp_state, cp_br   { ignore_bins asleep = binsof(cp_state.asleep) && binsof(cp_br) intersect {1}; }
      x_state_stall: cross cp_state, cp_stall;
    endgroup

    covergroup cg_switch;   // sampled each cycle
      // a branch/jump of one hart resolving while the other hart is fetching
      cp_xhart_redirect: coverpoint (vif.mon_cb.pc_src && vif.mon_cb.hart_ex != vif.mon_cb.hart_id);
      cp_mret:           coverpoint vif.mon_cb.mret;
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      cg_retire = new();
      cg_vpu    = new();
      cg_pipe   = new();
      cg_irq    = new();
      cg_switch = new();
    endfunction

    function void write(retire_item t);
      if (t.is_reset) return;
      tr    = t;
      ic    = classify(t.insn);
      taken = (t.pc_wdata != t.pc_rdata + 4);
      cg_retire.sample();
      if (ic inside {I_VPU_RELU, I_VPU_SIGM, I_VPU_QUANT, I_VPU_TANH}) begin
        vin  = $signed(t.rs1_rdata);
        vres = t.rd_wdata;
        cg_vpu.sample();
      end
    endfunction

    task run_phase(uvm_phase phase);
      forever begin
        @(vif.mon_cb);
        if (vif.mon_cb.rst_n !== 1'b1) continue;
        cg_pipe.sample();
        cg_switch.sample();
        if (vif.mon_cb.irq) cg_irq.sample();
      end
    endtask
  endclass

  // =========================================================================
  // Environment
  // =========================================================================
  class core_env extends uvm_env;
    `uvm_component_utils(core_env)
    core_cfg        cfg;
    core_status     status;
    mem_model       mem;
    imem_agent      imem;
    dmem_agent      dmem;
    irq_agent       irq;
    rvfi_monitor    rvfi_mon;
    core_scoreboard sb;
    core_coverage   cov;

    virtual imem_if imem_vif;
    virtual dmem_if dmem_vif;
    virtual sys_if  sys_vif;
    virtual rvfi_if rvfi_vif;
    virtual pipe_if pipe_vif;

    function new(string name, uvm_component parent); super.new(name, parent); endfunction

    function void build_phase(uvm_phase phase);
      if (!uvm_config_db#(core_cfg)::get(this, "", "cfg", cfg))
        cfg = core_cfg::type_id::create("cfg");
      if (!uvm_config_db#(virtual imem_if)::get(this, "", "imem_vif", imem_vif) ||
          !uvm_config_db#(virtual dmem_if)::get(this, "", "dmem_vif", dmem_vif) ||
          !uvm_config_db#(virtual sys_if )::get(this, "", "sys_vif",  sys_vif)  ||
          !uvm_config_db#(virtual rvfi_if)::get(this, "", "rvfi_vif", rvfi_vif) ||
          !uvm_config_db#(virtual pipe_if)::get(this, "", "pipe_vif", pipe_vif))
        `uvm_fatal("NOVIF", "a core virtual interface is missing")
      status   = core_status::type_id::create("status");
      mem      = mem_model::type_id::create("mem");
      imem     = imem_agent::type_id::create("imem", this);
      dmem     = dmem_agent::type_id::create("dmem", this);
      irq      = irq_agent::type_id::create("irq", this);
      rvfi_mon = rvfi_monitor::type_id::create("rvfi_mon", this);
      sb       = core_scoreboard::type_id::create("sb", this);
      cov      = core_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      imem.drv.vif = imem_vif;  imem.drv.mem = mem;  imem.drv.cfg = cfg;
      dmem.drv.vif = dmem_vif;  dmem.drv.mem = mem;  dmem.drv.cfg = cfg;
      dmem.mon.vif = dmem_vif;  dmem.mon.status = status;
      irq.drv.vif  = sys_vif;
      rvfi_mon.vif = rvfi_vif;
      sb.vif = rvfi_vif;  sb.cfg = cfg;  sb.dut_mem = mem;
      cov.vif = pipe_vif;
      rvfi_mon.ap.connect(sb.analysis_export);
      rvfi_mon.ap.connect(cov.analysis_export);
    endfunction
  endclass

  `include "core_seq_lib.sv"
  `include "core_test_lib.sv"

endpackage
