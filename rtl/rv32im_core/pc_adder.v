`timescale 1ns/1ps

module pc_adder (
    //select line input to control the src 
    input [1:0] pc_addsrc_i,
    // Inputs to the adder
    input [31:0] addsrc_reg_i, 
    input [31:0] addsrc_pc_i,
    // Sign Extended Immediates inputs 
    input [31:0] addsrc_uimm_i,
    //updated PC output 
    output reg [31:0] addout_o 
);

always @(*)begin
    case (pc_addsrc_i)
        2'b00: addout_o = 32'b0 + addsrc_uimm_i ;
        2'b01: addout_o = addsrc_pc_i + addsrc_uimm_i;
        2'b11: addout_o = (addsrc_reg_i  + addsrc_uimm_i) & 32'hfffffffe;
        default: addout_o = 32'b0;
    endcase 
end

endmodule
