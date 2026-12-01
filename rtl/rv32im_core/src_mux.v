`timescale 1ns/1ps

module src_mux (
    //
    input [31:0] regbank_i ,
    input [31:0] forward_mem_i ,
    input [31:0] forward_wb_i ,
    //control
    input [1:0] mux_control_i ,
    //output 
    output reg  [31:0] src_out_o

);

always @(*) begin
    case (mux_control_i)
        2'b00: src_out_o = regbank_i ;
        2'b01: src_out_o = forward_mem_i ;
        2'b10: src_out_o = forward_wb_i ;
        default: src_out_o = regbank_i ;
    endcase
end
endmodule
