`timescale 1ns/1ps

module mw_reg (
    //basic signals 
    input clk_i,
    // data
    input [31:0] execute_data_i,
    input [31:0] mem_data_i,
    input [31:0] pc_uimm_i,
    input [5:0] rb_waddr_i,
    input [31:0] pc_next_i,
    //control 
    input reg_wen_i,
    input [1:0] memtoreg_i,
    //pipeline control
    input flush_mw_i,
    input stall_mw_i,
    //output
    output [136:0] mwreg_out_o
);

reg [136:0] mw_reg;

always @(posedge clk_i) begin
    if (flush_mw_i) begin
        mw_reg <= 137'b0;
    end else if (!stall_mw_i) begin
        mw_reg <= {pc_next_i, rb_waddr_i, pc_uimm_i, mem_data_i, execute_data_i, reg_wen_i, memtoreg_i};
    end
end

assign mwreg_out_o = mw_reg;

endmodule
