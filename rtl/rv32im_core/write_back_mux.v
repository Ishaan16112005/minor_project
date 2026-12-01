`timescale 1ns/1ps

module write_back_mux (
    // input 
    input [31:0] alu_ans_i , 
    input [31:0] mem_data_i ,
    input [31:0] pc_next_i ,
    input [31:0] pc_uimm_i ,
    //control 
    input [1:0] wb_mux_ctrl_i ,
    //output
    output reg [31:0] wb_reg_src_o 
);
    
always @(*) begin
    wb_reg_src_o = 32'b0;
    case (wb_mux_ctrl_i)
        2'b00: wb_reg_src_o = alu_ans_i ;
        2'b01: wb_reg_src_o = mem_data_i ;
        2'b10: wb_reg_src_o = pc_next_i ;
        2'b11: wb_reg_src_o = pc_uimm_i ;
        default: wb_reg_src_o = 32'b0;
    endcase
end
endmodule
