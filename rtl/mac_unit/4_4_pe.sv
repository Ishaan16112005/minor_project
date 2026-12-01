`timescale 1ns/1ps

module pe_4_4 (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        phase_i,

    // 4x4 weights
    input  logic signed [7:0]  weight_00_00_i,
    input  logic signed [7:0]  weight_00_01_i,
    input  logic signed [7:0]  weight_00_02_i,
    input  logic signed [7:0]  weight_00_03_i,
    input  logic signed [7:0]  weight_01_00_i,
    input  logic signed [7:0]  weight_01_01_i,
    input  logic signed [7:0]  weight_01_02_i,
    input  logic signed [7:0]  weight_01_03_i,
    input  logic signed [7:0]  weight_02_00_i,
    input  logic signed [7:0]  weight_02_01_i,
    input  logic signed [7:0]  weight_02_02_i,
    input  logic signed [7:0]  weight_02_03_i,
    input  logic signed [7:0]  weight_03_00_i,
    input  logic signed [7:0]  weight_03_01_i,
    input  logic signed [7:0]  weight_03_02_i,
    input  logic signed [7:0]  weight_03_03_i,

    // 4 activation inputs
    input  logic signed [7:0]  act_data_in_00,
    input  logic signed [7:0]  act_data_in_01,
    input  logic signed [7:0]  act_data_in_02,
    input  logic signed [7:0]  act_data_in_03,

    // 4 partial sum inputs
    input  logic signed [31:0] part_sum_in_00,
    input  logic signed [31:0] part_sum_in_01,
    input  logic signed [31:0] part_sum_in_02,
    input  logic signed [31:0] part_sum_in_03,

    // 4 activation outputs
    output logic signed [7:0]  act_data_out_00,
    output logic signed [7:0]  act_data_out_01,
    output logic signed [7:0]  act_data_out_02,
    output logic signed [7:0]  act_data_out_03,

    // 4 partial sum outputs
    output logic signed [31:0] part_sum_out_00,
    output logic signed [31:0] part_sum_out_01,
    output logic signed [31:0] part_sum_out_02,
    output logic signed [31:0] part_sum_out_03
);

    // Intermediate links between 2x2 blocks
    logic signed [7:0]  act_link  [0:3][0:2];
    logic signed [31:0] sum_link  [0:2][0:3];

    // Connect inputs to links
    assign act_link[0][0] = act_data_in_00;
    assign act_link[1][0] = act_data_in_01;
    assign act_link[2][0] = act_data_in_02;
    assign act_link[3][0] = act_data_in_03;
    assign sum_link[0][0] = part_sum_in_00;
    assign sum_link[0][1] = part_sum_in_01;
    assign sum_link[0][2] = part_sum_in_02;
    assign sum_link[0][3] = part_sum_in_03;

    // Connect outputs from links
    assign act_data_out_00 = act_link[0][2];
    assign act_data_out_01 = act_link[1][2];
    assign act_data_out_02 = act_link[2][2];
    assign act_data_out_03 = act_link[3][2];
    assign part_sum_out_00 = sum_link[2][0];
    assign part_sum_out_01 = sum_link[2][1];
    assign part_sum_out_02 = sum_link[2][2];
    assign part_sum_out_03 = sum_link[2][3];

    // Instantiate 4 pe_2_2 blocks in a 2x2 grid
    pe_2_2 pe_00 (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .phase_i        (phase_i),
        // Weights for block 0_0
        .weight_00_i     (weight_00_00_i),
        .weight_01_i     (weight_00_01_i),
        .weight_10_i     (weight_01_00_i),
        .weight_11_i     (weight_01_01_i),
        // Activations
        .act_data_in_0   (act_link[0][0]),
        .act_data_in_1   (act_link[1][0]),
        // Partial Sums in
        .part_sum_in_0   (sum_link[0][0]),
        .part_sum_in_1   (sum_link[0][1]),
        // Activation out
        .act_data_out_0  (act_link[0][1]),
        .act_data_out_1  (act_link[1][1]),
        // Partial Sums out
        .part_sum_out_0  (sum_link[1][0]),
        .part_sum_out_1  (sum_link[1][1])
    );

    pe_2_2 pe_01 (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .phase_i        (phase_i),
        // Weights for block 0_1
        .weight_00_i     (weight_00_02_i),
        .weight_01_i     (weight_00_03_i),
        .weight_10_i     (weight_01_02_i),
        .weight_11_i     (weight_01_03_i),
        // Activations
        .act_data_in_0   (act_link[0][1]),
        .act_data_in_1   (act_link[1][1]),
        // Partial Sums in
        .part_sum_in_0   (sum_link[0][2]),
        .part_sum_in_1   (sum_link[0][3]),
        // Activation out
        .act_data_out_0  (act_link[0][2]),
        .act_data_out_1  (act_link[1][2]),
        // Partial Sums out
        .part_sum_out_0  (sum_link[1][2]),
        .part_sum_out_1  (sum_link[1][3])
    );

    pe_2_2 pe_10 (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .phase_i        (phase_i),
        // Weights for block 1_0
        .weight_00_i     (weight_02_00_i),
        .weight_01_i     (weight_02_01_i),
        .weight_10_i     (weight_03_00_i),
        .weight_11_i     (weight_03_01_i),
        // Activations
        .act_data_in_0   (act_link[2][0]),
        .act_data_in_1   (act_link[3][0]),
        // Partial Sums in
        .part_sum_in_0   (sum_link[1][0]),
        .part_sum_in_1   (sum_link[1][1]),
        // Activation out
        .act_data_out_0  (act_link[2][1]),
        .act_data_out_1  (act_link[3][1]),
        // Partial Sums out
        .part_sum_out_0  (sum_link[2][0]),
        .part_sum_out_1  (sum_link[2][1])
    );

    pe_2_2 pe_11 (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .phase_i        (phase_i),
        // Weights for block 1_1
        .weight_00_i     (weight_02_02_i),
        .weight_01_i     (weight_02_03_i),
        .weight_10_i     (weight_03_02_i),
        .weight_11_i     (weight_03_03_i),
        // Activations
        .act_data_in_0   (act_link[2][1]),
        .act_data_in_1   (act_link[3][1]),
        // Partial Sums in
        .part_sum_in_0   (sum_link[1][2]),
        .part_sum_in_1   (sum_link[1][3]),
        // Activation out
        .act_data_out_0  (act_link[2][2]),
        .act_data_out_1  (act_link[3][2]),
        // Partial Sums out
        .part_sum_out_0  (sum_link[2][2]),
        .part_sum_out_1  (sum_link[2][3])
    );

endmodule
