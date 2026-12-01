`timescale 1ns/1ps
`include "uvm_macros.svh"

module core_tb_top;
  import uvm_pkg::*;
  import core_pkg::*;

  logic clk = 1'b0;
  always #5 clk = ~clk;

  sys_if  sys  (clk);
  imem_if imem (clk, sys.rst_n);
  dmem_if dmem (clk, sys.rst_n);
  rvfi_if rvfi (clk, sys.rst_n);
  pipe_if pipe (clk, sys.rst_n);

  hart_core_top dut (
    .clk_i            (clk),
    .rst_n_i          (sys.rst_n),
    .irq_i            (sys.irq),
    .isr_base_adr_i   (sys.isr_base),
    .pc_base_adr_i    (sys.pc_base),
    .instruction_i    (imem.instr),
    .mem_read_data_i  (dmem.rdata),
    .i_ahb_ready_i    (imem.ready),
    .d_ahb_ready_i    (dmem.ready),
    .pc_curr_o        (imem.pc),
    .mem_addr_o       (dmem.addr),
    .mem_mask_o       (dmem.mask),
    .mem_write_data_o (dmem.wdata),
    .mem_wen_o        (dmem.wen),
    .mem_ren_o        (dmem.ren),
    .flush_fd_o(), .flush_de_o(), .flush_em_o(), .memtoreg_o(), .ex_out_o(), .ex_src_b_o(),
    .alusrcb_ctrl_o(), .aluf_zero_o(), .aluf_carry_o(), .pc_src_o(), .pc_adder_out_o(),
    .rs1_addr_o(), .rs2_addr_o(), .rd_addr_o(), .imm_sign_ext_o(), .branch_inst_o(),
    .jump_inst_o(), .rb_wen_o()
  );

  // ---------------- RVFI trace (hierarchical: hart_core_top does not export it) -------
  assign rvfi.valid     = dut.u_core_top.rvfi_valid;
  assign rvfi.order     = dut.u_core_top.rvfi_order;
  assign rvfi.insn      = dut.u_core_top.rvfi_insn;
  assign rvfi.pc_rdata  = dut.u_core_top.rvfi_pc_rdata;
  assign rvfi.pc_wdata  = dut.u_core_top.rvfi_pc_wdata;
  assign rvfi.rs1_addr  = dut.u_core_top.rvfi_rs1_addr;
  assign rvfi.rs2_addr  = dut.u_core_top.rvfi_rs2_addr;
  assign rvfi.rs1_rdata = dut.u_core_top.rvfi_rs1_rdata;
  assign rvfi.rs2_rdata = dut.u_core_top.rvfi_rs2_rdata;
  assign rvfi.rd_addr   = dut.u_core_top.rvfi_rd_addr;
  assign rvfi.rd_wdata  = dut.u_core_top.rvfi_rd_wdata;
  assign rvfi.rd_wen    = dut.u_core_top.mw_reg_wen;
  assign rvfi.mem_addr  = dut.u_core_top.rvfi_mem_addr;
  assign rvfi.mem_wmask = dut.u_core_top.rvfi_mem_wmask;
  assign rvfi.mem_rdata = dut.u_core_top.rvfi_mem_rdata;
  assign rvfi.mem_wdata = dut.u_core_top.rvfi_mem_wdata;
  assign rvfi.hart      = dut.u_core_top.mw_rb_waddr[5];

  // ---------------- pipeline probes (coverage) ----------------
  assign pipe.fwd_a        = dut.u_core_top.forward_muxa;
  assign pipe.fwd_b        = dut.u_core_top.forward_muxb;
  assign pipe.stall_pc     = dut.u_core_top.stall_pc;
  assign pipe.stall_fd     = dut.u_core_top.stall_fd;
  assign pipe.stall_mw     = dut.u_core_top.stall_mw;
  assign pipe.flush_fd     = dut.u_core_top.flush_fd;
  assign pipe.flush_de     = dut.u_core_top.flush_de;
  assign pipe.pc_src       = dut.u_core_top.pc_src;
  assign pipe.load_inst_ex = dut.u_core_top.de_load_inst;
  assign pipe.mac_stall    = dut.u_core_top.u_hazard_unit.mac_stall_i;
  assign pipe.mac_busy     = dut.mac_busy;
  assign pipe.mac_valid    = dut.mac_cmd_valid;
  assign pipe.mac_op       = dut.mac_cmd_op;
  assign pipe.i_ready      = imem.ready;
  assign pipe.d_ready      = dmem.ready;
  assign pipe.irq          = sys.irq;
  assign pipe.hart_state   = dut.curr_state;
  assign pipe.mret         = dut.mret;
  assign pipe.hart_ex      = dut.u_core_top.de_rb_waddr[5];
  assign pipe.hart_id      = dut.hart_id;

  initial begin
    // The register file has no reset: start from all-zero (both hart banks)
    for (int i = 0; i < 64; i++) rvfi.reg_poke(i, 32'd0);
    sys.rst_n    = 1'b0;
    sys.irq      = 1'b0;
    sys.pc_base  = 32'h0000_0000;
    sys.isr_base = 32'h0000_2000;
    imem.instr   = 32'h0000_0013;
    imem.ready   = 1'b1;
    dmem.rdata   = 32'd0;
    dmem.ready   = 1'b1;
    uvm_config_db#(virtual sys_if )::set(null, "uvm_test_top*", "sys_vif",  sys);
    uvm_config_db#(virtual imem_if)::set(null, "uvm_test_top*", "imem_vif", imem);
    uvm_config_db#(virtual dmem_if)::set(null, "uvm_test_top*", "dmem_vif", dmem);
    uvm_config_db#(virtual rvfi_if)::set(null, "uvm_test_top*", "rvfi_vif", rvfi);
    uvm_config_db#(virtual pipe_if)::set(null, "uvm_test_top*", "pipe_vif", pipe);
    run_test();
  end

`ifdef FSDB
  initial begin
    if ($test$plusargs("fsdb")) begin
      $fsdbDumpfile("waves.fsdb");
      $fsdbDumpvars(0, core_tb_top, "+all");
    end
  end
`endif
endmodule
