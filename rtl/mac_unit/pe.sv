`timescale 1ns/1ps

//processing element 
module pe (
    input   logic   clk_i,
    input   logic   rst_n_i,
    
    input   logic signed  [7:0]   weight_data_in,      //weights 
    input   logic signed  [7:0]   act_data_in,         //activation
    input   logic signed  [31:0]  part_sum_in,         //partial products 

    input   logic         phase_i,

    output  logic signed  [7:0]   act_data_out,
    output  logic signed  [31:0]  part_sum_out
);
    
logic signed [7:0]  weight_reg;
logic signed [7:0]  activation_reg;
logic signed [31:0] part_sum_reg;

logic signed [15:0] partial_temp;
logic signed [31:0] partial_ext;

always_ff @(posedge clk_i or negedge rst_n_i) begin
    if(!rst_n_i)begin
        weight_reg      <= '0;
        activation_reg  <= '0;
        part_sum_reg    <= '0;
    end else begin
        if (phase_i)
            weight_reg <= weight_data_in;
        activation_reg <= act_data_in ;
        part_sum_reg <= part_sum_in ;
    end
end

always_comb begin
    partial_temp = weight_reg * activation_reg ;
    partial_ext = 32'(partial_temp);     // signed -> sign-extended to 32 bits
    part_sum_out = part_sum_reg + partial_ext;
    act_data_out = activation_reg ; 
end   

endmodule
