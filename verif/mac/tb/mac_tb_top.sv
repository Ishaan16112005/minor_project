`timescale 1ns/1ps
`include "uvm_macros.svh"

module mac_tb_top;
  import uvm_pkg::*;
  import mac_pkg::*;

  logic clk = 1'b0;
  always #5 clk = ~clk;                  // 100 MHz

  mac_if vif (clk);

  mac_unit_top dut (
    .clk_i           (clk),
    .rst_n_i         (vif.rst_n),
    .mac_cmd_valid_i (vif.valid),
    .mac_cmd_op_i    (vif.op),
    .mac_cmd_data_i  (vif.data),
    .mac_cmd_imm_i   (vif.imm),
    .mac_cmd_ready_o (vif.ready),
    .mac_rdata_o     (vif.rdata),
    .mac_busy_o      (vif.busy)
  );

  initial begin
    vif.valid = 1'b0;
    vif.op    = '0;
    vif.data  = '0;
    vif.imm   = '0;
    vif.rst_n = 1'b0;                     // released by the test (reset_phase)
    uvm_config_db#(virtual mac_if)::set(null, "uvm_test_top*", "vif", vif);
    run_test();
  end

`ifdef FSDB
  initial begin
    if ($test$plusargs("fsdb")) begin
      $fsdbDumpfile("waves.fsdb");
      $fsdbDumpvars(0, mac_tb_top, "+all");
    end
  end
`endif
endmodule
