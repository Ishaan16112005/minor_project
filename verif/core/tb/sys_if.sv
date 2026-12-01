// Reset, interrupt and boot-address pins of hart_core_top
interface sys_if (input logic clk);
  logic        rst_n;
  logic        irq;
  logic [31:0] pc_base;
  logic [31:0] isr_base;

  clocking drv_cb @(posedge clk);
    default input #1step output #1;
    output irq;
  endclocking
  clocking mon_cb @(posedge clk);
    default input #1step;
    input rst_n, irq;
  endclocking
endinterface
