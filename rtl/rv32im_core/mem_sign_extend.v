`timescale 1ns/1ps

module mem_sign_extend (
    // control
    input [2:0] sign_ext_i,
    input [1:0] byte_offset_i,
    // input 
    input [31:0] mem_data_i,
    // output 
    output reg [31:0] sign_mem_data_o
);

reg [31:0] shifted_data;

always @(*) begin
    shifted_data = mem_data_i >> {byte_offset_i,3'b000} ;
    sign_mem_data_o = 32'b0;
    case (sign_ext_i)
    3'b000: sign_mem_data_o = {{24{shifted_data[7]}},shifted_data[7:0]};
    3'b001: sign_mem_data_o = {{16{shifted_data[15]}},shifted_data[15:0]};
    3'b010: sign_mem_data_o = shifted_data ;
    3'b100: sign_mem_data_o = {{24{1'b0}},shifted_data[7:0]};
    3'b101: sign_mem_data_o = {{16{1'b0}},shifted_data[15:0]};
    default: sign_mem_data_o = 32'b0;
    endcase
end
endmodule
