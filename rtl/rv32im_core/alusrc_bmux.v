`timescale 1ns/1ps

module alusrc_bmux (
    //input 
    input [31:0] signext_uimm ,
    input [31:0] regsrc_b_i ,
    //control 
    input alusrcb_ctrl_i ,
    //output
    output reg [31:0] alusrc_b_o 
);

always @(*) begin
    alusrc_b_o = 32'b0;
    if (alusrcb_ctrl_i == 1'b0)begin
        alusrc_b_o = regsrc_b_i;
    end else begin
        alusrc_b_o = signext_uimm;
    end
end
endmodule
