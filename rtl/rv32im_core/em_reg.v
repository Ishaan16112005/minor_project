`timescale 1ns/1ps

module em_reg (
    //basic signals 
    input clk_i,
    // data
    input [31:0] execute_data_i,
    input [31:0] data_b_i,
    input [31:0] pc_uimm_i,
    input [5:0] rb_waddr_i,
    input [31:0] pc_next_i,
    //control
    input reg_wen_i,
    input [1:0] memtoreg_i,
    input [2:0] lsu_ctrl_i,
    input mem_wen_i,
    input mem_ren_i,
    input load_inst_i,  
    input store_inst_i,
    // pipeline control
    input flush_em_i,
    input stall_em_i,
    //output
    output [143:0] emreg_out_o
);

reg [143:0] em_reg;

always @(posedge clk_i) begin
    if (flush_em_i) begin
        em_reg <= 144'b0;
    end else if (!stall_em_i) begin
        em_reg <= {mem_wen_i, mem_ren_i, pc_next_i, rb_waddr_i, pc_uimm_i, data_b_i, execute_data_i,
                   reg_wen_i, memtoreg_i, lsu_ctrl_i, load_inst_i, store_inst_i};  
    end
end

assign emreg_out_o = em_reg;
    
endmodule
