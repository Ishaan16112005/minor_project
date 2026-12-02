`timescale 1ns/1ps

module regfile (
    //basic signals 
    input clk_i,
    //reg address 
    input [5:0] addr_a_i,             //first 
    input [5:0] addr_b_i,             //Second             
    input [5:0] addr_d_i,             //destination address 
    //write data
    input [31:0] data_d_i,
    // control signals
    input reg_wen_i,
    //output 
    output [31:0] data_a_o,
    output [31:0] data_b_o
);

reg [31:0] register_array [0:63];

// x0 is hardwired per hart: hart 1's x0 is address 32, so only bits [4:0] matter
assign data_a_o = (addr_a_i[4:0] == 5'd0) ? 32'd0 : register_array[addr_a_i];
assign data_b_o = (addr_b_i[4:0] == 5'd0) ? 32'd0 : register_array[addr_b_i]; 

always @(negedge clk_i ) begin
    if (reg_wen_i == 1'b1 && addr_d_i[4:0] != 5'd0) begin
        register_array[addr_d_i] <= data_d_i;
    end 
end

endmodule
