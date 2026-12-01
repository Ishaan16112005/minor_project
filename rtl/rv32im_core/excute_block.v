`timescale 1ns/1ps

module execute_block (
    // Clock and Reset
    input wire clk_i,
    input wire rst_n_i,

    // ALU Source Inputs
    input wire [31:0] regsrc_a_i,
    input wire [31:0] regsrc_b_i,
    input wire [31:0] signext_uimm_i,

    // Control Signals
    input wire alu_en_i,
    input wire branch_inst_i,
    input wire jump_inst_i,
    input wire alusrcb_ctrl_i,
    input wire [3:0] alu_funct_i,

    // PC Adder inputs
    input wire [1:0] pc_addsrc_i,
    input wire [31:0] addsrc_pc_i,

    // MAC instruction control inputs (from DE pipeline register)
    input wire mac_ldw_i,
    input wire mac_lda_i,
    input wire mac_cfg_i,
    input wire mac_go_i,
    input wire mac_rdr_i,
    input wire mac_stat_i,

    // VPU instruction control inputs
    input wire vpu_en_i,
    input wire [2:0] vpu_op_i,

    // Outputs
    output wire [31:0] ex_out_o,
    output wire pc_src_o,
    output wire [31:0] pc_adder_out_o,
    output wire aluf_zero_o,
    output wire aluf_carry_o,

    // MAC sideband interface (to mac_rx_ctrl)
    output wire        mac_cmd_valid_o,
    output wire [2:0]  mac_cmd_op_o,    // funct3 encoding
    output wire [31:0] mac_cmd_data_o,  // rs1 data
    output wire [11:0] mac_cmd_imm_o,   // immediate field
    input  wire        mac_cmd_ready_i,
    input  wire [31:0] mac_rdata_i,     // result from MAC.RDR / MAC.STAT
    input  wire        mac_busy_i       // MAC unit busy (for non-blocking stall on MAC.RDR)
);

    // Internal Signals
    wire [31:0] alusrc_a_w;
    wire [31:0] alusrc_b_w;
    wire [3:0] aluctrl_w;
    wire [31:0] alu_ans_w;
    wire aluf_zero_w;
    wire aluf_carry_w;
    wire alu_en_w;

    assign aluf_zero_o = aluf_zero_w;
    assign aluf_carry_o = aluf_carry_w;

    // Wire up ALU source A (directly from register file)
    assign alusrc_a_w = regsrc_a_i;

    // ALU Source B Multiplexer
    alusrc_bmux u_alusrc_bmux (
        .signext_uimm(signext_uimm_i),
        .regsrc_b_i(regsrc_b_i),
        .alusrcb_ctrl_i(alusrcb_ctrl_i),
        .alusrc_b_o(alusrc_b_w)
    );

    // ALU Control Unit (M-unit logic removed)
    aluctrl u_aluctrl (
        .alu_funct_i(alu_funct_i),
        .alu_en_i(alu_en_i),
        .branch_inst_i(branch_inst_i),
        .alu_en_o(alu_en_w),
        .aluctrl_o(aluctrl_w)
    );

    // ALU
    alu u_alu (
        .alusrc_a_i(alusrc_a_w),
        .alusrc_b_i(alusrc_b_w),
        .aluctrl_i(aluctrl_w),
        .alu_en_i(alu_en_w),
        .alu_ans_o(alu_ans_w),
        .aluf_zero_o(aluf_zero_w),
        .aluf_carry_o(aluf_carry_w)
    );

    // VPU
    wire [31:0] vpu_out_w;
    
    vpu u_vpu (
        .vpu_en_i(vpu_en_i),
        .vpu_op_i(vpu_op_i),
        .data_a_i(regsrc_a_i),
        .data_b_i(regsrc_b_i),
        .vpu_out_o(vpu_out_w)
    );

    // Execute Output — ALU result, MAC read data, or VPU result
    // MAC.RDR and MAC.STAT route mac_rdata_i
    // VPU operations route vpu_out_w
    assign ex_out_o = vpu_en_i ? vpu_out_w :
                      (mac_rdr_i || mac_stat_i) ? mac_rdata_i : 
                      alu_ans_w;

    // MAC Command Generation
    wire mac_any = mac_ldw_i | mac_lda_i | mac_cfg_i | mac_go_i | mac_rdr_i | mac_stat_i;
    assign mac_cmd_valid_o = mac_any;
    assign mac_cmd_op_o    = mac_ldw_i  ? 3'b000 :
                             mac_lda_i  ? 3'b001 :
                             mac_cfg_i  ? 3'b010 :
                             mac_go_i   ? 3'b011 :
                             mac_rdr_i  ? 3'b100 :
                             mac_stat_i ? 3'b101 : 3'b111;
    assign mac_cmd_data_o  = regsrc_a_i;           // rs1 value
    assign mac_cmd_imm_o   = signext_uimm_i[11:0]; // immediate encoding

    // Jump/Branch Control
    jubr_ctrl u_jrbr_ctrl (
        .branch_inst_i(branch_inst_i),
        .jump_inst_i(jump_inst_i),
        .aluf_zero_i(aluf_zero_w),
        .pc_src_o(pc_src_o)
    );

    // PC Adder
    pc_adder u_pc_adder (
        .pc_addsrc_i(pc_addsrc_i),
        .addsrc_reg_i(regsrc_a_i),
        .addsrc_pc_i(addsrc_pc_i),
        .addsrc_uimm_i(signext_uimm_i),
        .addout_o(pc_adder_out_o)
    );

endmodule
