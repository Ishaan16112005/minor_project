`timescale 1ns/1ps

module de_reg (
    //basic signals 
    input clk_i,
    // data
    input [31:0] data_a_i,
    input [31:0] data_b_i,
    input [31:0] suimm_i,
    input [5:0] rb_waddr_i,
    input [31:0] pc_curr_i,
    input [31:0] pc_next_i,
    //forwarding logic 
    input [5:0] rb_raddr_a_i,
    input [5:0] rb_raddr_b_i,
    //control signals 
    input branch_inst_i,
    input jump_inst_i,
    input reg_wen_i,
    input [1:0] memtoreg_i,
    input [2:0] lsu_ctrl_i,
    input mem_wen_i,
    input mem_ren_i,
    input load_inst_i,  
    input store_inst_i,
    input alusrcb_ctrl_i,
    input alu_en_i,
    input [3:0] alu_funct_i,
    //MAC custom instruction controls
    input mac_ldw_i,
    input mac_lda_i,
    input mac_cfg_i,
    input mac_go_i,
    input mac_rdr_i,
    input mac_stat_i,
    // VPU custom instruction controls
    input vpu_en_i,
    input [2:0] vpu_op_i,
    input [1:0] pc_addsrc_i,
    // pipeline control
    input flush_de_i,
    input stall_de_i,
    //output
    output [207:0] dereg_out_o
);

reg [207:0] de_reg;

always @(posedge clk_i) begin
    if (flush_de_i) begin
        de_reg <= {208'b0};
    end else if (!stall_de_i) begin
        de_reg <= {mem_wen_i,
                   mem_ren_i,
                   pc_addsrc_i,
                   pc_next_i,
                   pc_curr_i,
                   rb_waddr_i,
                   suimm_i,
                   data_b_i,
                   data_a_i,
                   rb_raddr_b_i,
                   rb_raddr_a_i,
                   branch_inst_i,
                   jump_inst_i,
                   reg_wen_i,
                   memtoreg_i,
                   lsu_ctrl_i,
                   load_inst_i,
                   store_inst_i,
                   alusrcb_ctrl_i,
                   alu_en_i,
                   alu_funct_i,
                   mac_ldw_i,
                   mac_lda_i,
                   mac_cfg_i,
                   mac_go_i,
                   mac_rdr_i,
                   mac_stat_i,
                   vpu_en_i,
                   vpu_op_i};
    end
end

assign dereg_out_o = de_reg;

endmodule
