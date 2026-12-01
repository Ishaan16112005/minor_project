`timescale 1ns/1ps

module decode_block (
    input clk_i,
    // input 
    input [31:0] instr_i,
    //inputs signal from writeback stage 
    input [31:0] data_d_wb_i,
    input rb_wen_wb_i,
    input [5:0] rb_waddr_wb_i,
    //hart id 
    input hart_id_i,
    // control signals 
    output wire rb_wen_o,
    output wire [5:0] rb_waddr_o,
    output wire alusrcb_ctrl_o,
    output wire alu_en_o,
    output wire [3:0] alu_funct_o,
    output wire [1:0] pc_addsrc_o,
    output wire mem_wen_o,
    output wire mem_ren_o,
    output wire [2:0] lsu_ctrl_o,
    output wire [1:0] memtoreg_o,
    output wire jump_inst_o,
    output wire branch_inst_o,
    output wire load_inst_o,
    output wire store_inst_o,
    output wire [31:0] imm_sign_ext_o,
    //MAC custom instruction outputs
    output wire mac_ldw_o,
    output wire mac_lda_o,
    output wire mac_cfg_o,
    output wire mac_go_o,
    output wire mac_rdr_o,
    output wire mac_stat_o,
    //VPU custom instruction outputs
    output wire vpu_en_o,
    output wire [2:0] vpu_op_o,
    //output 
    output wire [31:0] rb_data_a_o,
    output wire [31:0] rb_data_b_o,
    //interupt signals 
    output wire mret_o,
    //pipeline output 
    output wire [5:0] rb_raddr_a_o,
    output wire [5:0] rb_raddr_b_o,
    output wire illegal_instr_o
);

wire [4:0] rb_raddr_a ;
wire [4:0] rb_raddr_b ;
wire [4:0] rb_waddr ;

decoder decoder_inst (
    .instr(instr_i),
    .instr_alu_i(instr_i),
    .rb_wen_o(rb_wen_o),
    .rb_raddr_a_o(rb_raddr_a),
    .rb_raddr_b_o(rb_raddr_b),
    .rb_waddr_o(rb_waddr),
    .alusrcb_ctrl_o(alusrcb_ctrl_o),
    .alu_en_o(alu_en_o),
    .alu_funct_o(alu_funct_o),
    .mac_ldw_o(mac_ldw_o),
    .mac_lda_o(mac_lda_o),
    .mac_cfg_o(mac_cfg_o),
    .mac_go_o(mac_go_o),
    .mac_rdr_o(mac_rdr_o),
    .mac_stat_o(mac_stat_o),
    .vpu_en_o(vpu_en_o),
    .vpu_op_o(vpu_op_o),
    .pc_addsrc_o(pc_addsrc_o),
    .mem_wen_o(mem_wen_o),
    .mem_ren_o(mem_ren_o),
    .lsu_ctrl_o(lsu_ctrl_o),
    .memtoreg_o(memtoreg_o),
    .jump_inst_o(jump_inst_o),
    .branch_inst_o(branch_inst_o),
    .load_inst_o(load_inst_o),
    .store_inst_o(store_inst_o),
    .imm_sign_ext_o(imm_sign_ext_o),
    .mret_o(mret_o),
    .illegal_instr_o(illegal_instr_o)
);

regfile regfile(
    .clk_i(clk_i),
    .addr_a_i({hart_id_i, rb_raddr_a}),
    .addr_b_i({hart_id_i, rb_raddr_b}),
    .addr_d_i(rb_waddr_wb_i),
    .data_d_i(data_d_wb_i),
    .reg_wen_i(rb_wen_wb_i),
    .data_a_o(rb_data_a_o),
    .data_b_o(rb_data_b_o)
);

assign rb_raddr_a_o = {hart_id_i, rb_raddr_a} ;
assign rb_raddr_b_o = {hart_id_i, rb_raddr_b} ;
assign rb_waddr_o   = {hart_id_i, rb_waddr} ;

endmodule
