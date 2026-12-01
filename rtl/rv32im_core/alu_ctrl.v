`timescale 1ns / 1ps

module aluctrl (
    // funct 3 
    input [3:0] alu_funct_i,
    // enables 
    input alu_en_i,
    //branch and jump operation 
    input branch_inst_i,
    //output 
    output wire alu_en_o,
    output reg [3:0] aluctrl_o
);

  assign alu_en_o = alu_en_i;

  always @(*) begin
    aluctrl_o = 4'b0000;

    if (alu_en_i) begin
      if (branch_inst_i) begin
        case ({
          alu_funct_i[2:0]
        })
          3'b000:  aluctrl_o = 4'b1011;
          3'b001:  aluctrl_o = 4'b1100;
          3'b100:  aluctrl_o = 4'b0010;
          3'b101:  aluctrl_o = 4'b1010;
          3'b110:  aluctrl_o = 4'b0011;
          3'b111:  aluctrl_o = 4'b1001;
          default: aluctrl_o = 4'b0000;
        endcase
      end else aluctrl_o = alu_funct_i;
    end else begin
      aluctrl_o = 4'b0000;
    end
  end
endmodule
