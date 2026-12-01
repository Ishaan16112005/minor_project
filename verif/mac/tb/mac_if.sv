// Sideband command interface of mac_unit_top
interface mac_if (input logic clk);
  logic        rst_n;
  logic        valid;
  logic [2:0]  op;
  logic [31:0] data;
  logic [11:0] imm;
  logic        ready;
  logic [31:0] rdata;
  logic        busy;

  // Inputs are sampled just before the edge (#1step), outputs driven 1ns after it.
  clocking drv_cb @(posedge clk);
    default input #1step output #1;
    output valid, op, data, imm;
    input  ready, rdata, busy;
  endclocking

  clocking mon_cb @(posedge clk);
    default input #1step;
    input rst_n, valid, op, data, imm, ready, rdata, busy;
  endclocking
endinterface
