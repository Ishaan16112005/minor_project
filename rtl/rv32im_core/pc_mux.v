`timescale 1ns/1ps

module pc_mux (
    //inputs 
    input [31:0] pc_s1_i ,             //normal pc +4 
    input [31:0] pc_s2_i ,             //pc Plus sign extended immedated 
    //control
    input pc_src_i, 
    //output 
    output reg [31:0] pc_out_o 
);

always @(*) begin
    case (pc_src_i)
        1'b0: pc_out_o = pc_s1_i ;
        1'b1: pc_out_o = pc_s2_i ;  
        default: pc_out_o = 32'b0 ;
    endcase
end
endmodule
