// RISC-V Formal Interface retirement trace (core_top is compiled with
// +define+RVFI_DEBUG; the TB top connects these hierarchically), plus the
// hart tag of the retiring instruction and a register-file backdoor.
interface rvfi_if (input logic clk, input logic rst_n);
  logic        valid;
  logic [64:0] order;
  logic [31:0] insn;
  logic [31:0] pc_rdata;
  logic [31:0] pc_wdata;
  logic [4:0]  rs1_addr, rs2_addr;
  logic [31:0] rs1_rdata, rs2_rdata;
  logic [4:0]  rd_addr;
  logic [31:0] rd_wdata;
  logic        rd_wen;      // MW-stage register write enable
  logic [31:0] mem_addr;
  logic [3:0]  mem_wmask;
  logic [31:0] mem_rdata;
  logic [31:0] mem_wdata;
  logic        hart;        // MW-stage hart tag (mw_rb_waddr[5])

  clocking mon_cb @(posedge clk);
    default input #1step;
    input valid, order, insn, pc_rdata, pc_wdata, rs1_addr, rs2_addr, rs1_rdata, rs2_rdata,
          rd_addr, rd_wdata, rd_wen, mem_addr, mem_wmask, mem_rdata, mem_wdata, hart, rst_n;
  endclocking

  // Backdoor access to the banked register file (64 x 32: {hart, reg})
  function automatic logic [31:0] reg_peek(int idx);
    return core_tb_top.dut.u_core_top.u_decode_block.regfile.register_array[idx];
  endfunction
  function automatic void reg_poke(int idx, logic [31:0] v);
    core_tb_top.dut.u_core_top.u_decode_block.regfile.register_array[idx] = v;
  endfunction
endinterface
