`timescale 1ns/1ps

module vpu (
    input  wire        vpu_en_i,
    input  wire [2:0]  vpu_op_i,      // 000: RELU, 001: SIGMOID, 010: QUANTIZE, 011: TANH
    input  wire [31:0] data_a_i,      // Input data (e.g., 32-bit MAC partial sum)
    input  wire [31:0] data_b_i,      // Parameters (rs2)
    
    output wire [31:0] vpu_out_o
);

    wire signed [31:0] in_val = data_a_i;
    
    // 1. ReLU (Rectified Linear Unit)
    wire [31:0] relu_out = (in_val > 0) ? in_val : 32'd0;
    
    // 2. Sigmoid (Piecewise Linear Approximation in Q24.8 format)
    wire signed [31:0] sig_temp = (in_val >>> 2) + 32'sd128;
    wire [31:0] sigmoid_out = (in_val >= 32'sd512)  ? 32'd256 :
                              (in_val <= -32'sd512) ? 32'd0 :
                              sig_temp;
                              
    // 3. Tanh (Piecewise Linear Approximation in Q24.8 format)
    wire [31:0] tanh_out = (in_val >= 32'sd256)  ? 32'd256 :
                           (in_val <= -32'sd256) ? -32'd256 :
                           in_val;
                           
    // 4. Quantization (Scale and Shift)
    wire signed [15:0] quant_scale = data_b_i[15:0];
    wire [7:0]         quant_shift = data_b_i[23:16];
    
    wire signed [47:0] quant_mul = in_val * quant_scale;
    wire signed [47:0] quant_shifted = quant_mul >>> quant_shift;
    
    // Clamp to 8-bit signed range [-128, 127]
    wire [31:0] quant_out = (quant_shifted > 48'sd127) ? 32'd127 :
                            (quant_shifted < -48'sd128) ? -32'd128 :
                            quant_shifted[31:0];
                            
    // Output Multiplexer
    assign vpu_out_o = (vpu_op_i == 3'b000) ? relu_out :
                       (vpu_op_i == 3'b001) ? sigmoid_out :
                       (vpu_op_i == 3'b010) ? quant_out :
                       (vpu_op_i == 3'b011) ? tanh_out :
                       32'd0;

endmodule
