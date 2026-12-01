`timescale 1ns/1ps

module  alu(
    //source 
    input [31:0] alusrc_a_i ,
    input [31:0] alusrc_b_i ,
    
    //control
    input [3:0] aluctrl_i ,
    input alu_en_i,

    //Outputs 
    output reg [31:0] alu_ans_o, 
    //flags 
    output reg aluf_zero_o,
    output reg aluf_carry_o
);

always @(*) begin

    aluf_carry_o = 1'b0;
    alu_ans_o = 32'b0;
    
    if(alu_en_i) begin
        case (aluctrl_i)
            // Addition 
            4'b0000: alu_ans_o = alusrc_a_i + alusrc_b_i ;
            //logical left shift 
            4'b0001: alu_ans_o = alusrc_a_i << alusrc_b_i[4:0];
            //set less than 
            4'b0010: alu_ans_o = (($signed(alusrc_a_i) < $signed(alusrc_b_i)) ? 32'b1 : 32'b0);
            //set less than unsigned  
            4'b0011: alu_ans_o = ((alusrc_a_i < alusrc_b_i) ? 32'b1 : 32'b0);
            //xor 
            4'b0100: alu_ans_o = alusrc_a_i ^ alusrc_b_i;
            //logical right shift 
            4'b0101: alu_ans_o = alusrc_a_i >> alusrc_b_i[4:0];
            //bitwise or 
            4'b0110: alu_ans_o = alusrc_a_i | alusrc_b_i;
            //bitwise and 
            4'b0111: alu_ans_o = alusrc_a_i & alusrc_b_i;
            //Substraction 
            4'b1000: alu_ans_o = alusrc_a_i - alusrc_b_i ;
            // Branch comparison: BGEU (unsigned >= )
            4'b1001: alu_ans_o = (alusrc_a_i >= alusrc_b_i) ? 32'b1 : 32'b0;
            // Branch comparison: BGE (signed >= )
            4'b1010: alu_ans_o = ($signed(alusrc_a_i) >= $signed(alusrc_b_i)) ? 32'b1 : 32'b0;
            // Branch comparison: BEQ (equal)
            4'b1011: alu_ans_o = (alusrc_a_i == alusrc_b_i) ? 32'b1 : 32'b0;
            // Branch comparison: BNE (not equal)
            4'b1100: alu_ans_o = (alusrc_a_i != alusrc_b_i) ? 32'b1 : 32'b0;
            //Arithmatic right shift 
            4'b1101: alu_ans_o = $signed(alusrc_a_i) >>> alusrc_b_i[4:0];
 
            default: alu_ans_o = 32'b0;
        endcase

    end else begin
        aluf_carry_o = 1'b0;
        alu_ans_o = 32'b0;
    end

    // Calculate zero flag based on result (applies to arithmetic and comparison ops)
    aluf_zero_o = (alu_ans_o == 32'b0) ? 1'b1 : 1'b0;
    
end
    
endmodule   
