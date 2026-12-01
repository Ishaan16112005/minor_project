`timescale 1ns/1ps

// MAC accelerator: command controller + 4x4 weight-stationary systolic array
module mac_unit_top (
    input  logic        clk_i,
    input  logic        rst_n_i,

    // Core sideband interface
    input  logic        mac_cmd_valid_i,
    input  logic [2:0]  mac_cmd_op_i,
    input  logic [31:0] mac_cmd_data_i,
    input  logic [11:0] mac_cmd_imm_i,
    output logic        mac_cmd_ready_o,
    output logic [31:0] mac_rdata_o,
    output logic        mac_busy_o
);

    logic               pe_phase;
    logic signed [7:0]  pe_weight  [0:3][0:3];
    logic signed [7:0]  pe_act     [0:3];
    logic signed [31:0] pe_psum_in [0:3];
    logic signed [31:0] pe_psum_out[0:3];

    mac_rx_ctrl u_mac_rx_ctrl (
        .clk_i         (clk_i),
        .rst_n_i       (rst_n_i),
        .cmd_valid_i   (mac_cmd_valid_i),
        .cmd_op_i      (mac_cmd_op_i),
        .cmd_data_i    (mac_cmd_data_i),
        .cmd_imm_i     (mac_cmd_imm_i),
        .cmd_ready_o   (mac_cmd_ready_o),
        .rdata_o       (mac_rdata_o),
        .busy_o        (mac_busy_o),
        .pe_phase_o    (pe_phase),
        .pe_weight_o   (pe_weight),
        .pe_act_o      (pe_act),
        .pe_psum_in_o  (pe_psum_in),
        .pe_psum_out_i (pe_psum_out)
    );

    // 4x4 PE systolic array (built from four 2x2 blocks)
    pe_4_4 u_pe_4_4 (
        .clk_i   (clk_i),
        .rst_n_i (rst_n_i),
        .phase_i (pe_phase),

        .weight_00_00_i(pe_weight[0][0]), .weight_00_01_i(pe_weight[0][1]), .weight_00_02_i(pe_weight[0][2]), .weight_00_03_i(pe_weight[0][3]),
        .weight_01_00_i(pe_weight[1][0]), .weight_01_01_i(pe_weight[1][1]), .weight_01_02_i(pe_weight[1][2]), .weight_01_03_i(pe_weight[1][3]),
        .weight_02_00_i(pe_weight[2][0]), .weight_02_01_i(pe_weight[2][1]), .weight_02_02_i(pe_weight[2][2]), .weight_02_03_i(pe_weight[2][3]),
        .weight_03_00_i(pe_weight[3][0]), .weight_03_01_i(pe_weight[3][1]), .weight_03_02_i(pe_weight[3][2]), .weight_03_03_i(pe_weight[3][3]),

        // Activations enter from the left, one per row
        .act_data_in_00(pe_act[0]), .act_data_in_01(pe_act[1]),
        .act_data_in_02(pe_act[2]), .act_data_in_03(pe_act[3]),

        // Partial sums enter from the top, one per column
        .part_sum_in_00(pe_psum_in[0]), .part_sum_in_01(pe_psum_in[1]),
        .part_sum_in_02(pe_psum_in[2]), .part_sum_in_03(pe_psum_in[3]),

        // Activations leaving the right edge are unused
        .act_data_out_00(), .act_data_out_01(), .act_data_out_02(), .act_data_out_03(),

        // Results leave from the bottom, one per column
        .part_sum_out_00(pe_psum_out[0]), .part_sum_out_01(pe_psum_out[1]),
        .part_sum_out_02(pe_psum_out[2]), .part_sum_out_03(pe_psum_out[3])
    );

endmodule
