// Data port of hart_core_top (EM stage, combinational read, write at clock edge)
interface dmem_if (input logic clk, input logic rst_n);
  logic [31:0] addr;     // word aligned
  logic [3:0]  mask;     // byte enables for stores
  logic [31:0] wdata;    // already shifted to the byte lanes
  logic        wen;
  logic        ren;
  logic [31:0] rdata;    // memory -> DUT (combinational)
  logic        ready;    // 0 = wait state

  clocking drv_cb @(posedge clk);
    default input #1step output #1;
    output ready;
  endclocking
  clocking mon_cb @(posedge clk);
    default input #1step;
    input addr, mask, wdata, wen, ren, rdata, ready, rst_n;
  endclocking
endinterface
