// Instruction port of hart_core_top (combinational read, ready = wait state)
interface imem_if (input logic clk, input logic rst_n);
  logic [31:0] pc;       // DUT -> memory
  logic [31:0] instr;    // memory -> DUT (combinational)
  logic        ready;    // 0 = wait state (whole pipeline stalls)

  clocking drv_cb @(posedge clk);
    default input #1step output #1;
    output ready;
  endclocking
  clocking mon_cb @(posedge clk);
    default input #1step;
    input pc, instr, ready, rst_n;
  endclocking
endinterface
