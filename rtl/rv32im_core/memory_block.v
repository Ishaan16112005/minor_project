`timescale 1ns/1ps

module memory_block (
    //inputs 
    input [31:0] alu_ans_i ,
    //control 
    input [2:0] lsu_ctrl_i,
    input load_inst_i,
    input store_inst_i,
    //input to memory 
    input [31:0] mem_data_i,
    //output  
    output [31:0] sign_mem_data_o,
    //output to memory
    output [3:0] mem_mask_o,
    //memory address 
    output [31:0] mem_addr_o,
    //pipeline output 
    output invalid_mem_access_o 
);

wire [2:0] sign_ext_w;
wire [1:0] byte_offset_w;

lsu lsu(
    .lsu_ctrl_i(lsu_ctrl_i),
    .load_inst_i(load_inst_i),
    .store_inst_i(store_inst_i),
    .ex_out_i(alu_ans_i),
    .byte_offset_o(byte_offset_w),
    .mem_mask_o(mem_mask_o),
    .sign_ext_o(sign_ext_w),
    .mem_addr_o(mem_addr_o),
    .invalid_mem_access_o(invalid_mem_access_o)
); 

mem_sign_extend mem_sign_extend(
    .sign_ext_i(sign_ext_w),
    .mem_data_i(mem_data_i),
    .byte_offset_i(byte_offset_w),
    .sign_mem_data_o(sign_mem_data_o)
);
endmodule
