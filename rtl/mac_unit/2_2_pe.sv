`timescale 1ns/1ps

module pe_2_2 (
	input  logic        clk_i,
	input  logic        rst_n_i,
	input  logic        phase_i,

	input  logic signed [7:0]  weight_00_i,
	input  logic signed [7:0]  weight_01_i,
	input  logic signed [7:0]  weight_10_i,
	input  logic signed [7:0]  weight_11_i,
	input  logic signed [7:0]  act_data_in_0,
	input  logic signed [7:0]  act_data_in_1,
	input  logic signed [31:0] part_sum_in_0,
	input  logic signed [31:0] part_sum_in_1,

	output logic signed [7:0]  act_data_out_0,
	output logic signed [7:0]  act_data_out_1,
	output logic signed [31:0] part_sum_out_0,
	output logic signed [31:0] part_sum_out_1
);

	logic signed [7:0]  act_link  [0:1][0:2];
	logic signed [31:0] sum_link  [0:2][0:1];

	assign act_link[0][0] = act_data_in_0;
	assign act_link[1][0] = act_data_in_1;
	assign sum_link[0][0] = part_sum_in_0;
	assign sum_link[0][1] = part_sum_in_1;

	assign act_data_out_0 = act_link[0][2];
	assign act_data_out_1 = act_link[1][2];
	assign part_sum_out_0 = sum_link[2][0];
	assign part_sum_out_1 = sum_link[2][1];

	pe pe_00 (
		.clk_i          (clk_i),
		.rst_n_i        (rst_n_i),
		.weight_data_in (weight_00_i),
		.act_data_in    (act_link[0][0]),
		.part_sum_in    (sum_link[0][0]),
		.phase_i        (phase_i),
		.act_data_out   (act_link[0][1]),
		.part_sum_out   (sum_link[1][0])
	);

	pe pe_01 (
		.clk_i          (clk_i),
		.rst_n_i        (rst_n_i),
		.weight_data_in (weight_01_i),
		.act_data_in    (act_link[0][1]),
		.part_sum_in    (sum_link[0][1]),
		.phase_i        (phase_i),
		.act_data_out   (act_link[0][2]),
		.part_sum_out   (sum_link[1][1])
	);

	pe pe_10 (
		.clk_i          (clk_i),
		.rst_n_i        (rst_n_i),
		.weight_data_in (weight_10_i),
		.act_data_in    (act_link[1][0]),
		.part_sum_in    (sum_link[1][0]),
		.phase_i        (phase_i),
		.act_data_out   (act_link[1][1]),
		.part_sum_out   (sum_link[2][0])
	);

	pe pe_11 (
		.clk_i          (clk_i),
		.rst_n_i        (rst_n_i),
		.weight_data_in (weight_11_i),
		.act_data_in    (act_link[1][1]),
		.part_sum_in    (sum_link[1][1]),
		.phase_i        (phase_i),
		.act_data_out   (act_link[1][2]),
		.part_sum_out   (sum_link[2][1])
	);

endmodule
