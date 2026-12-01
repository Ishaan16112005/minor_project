`timescale 1ns/1ps

module pc_incr (
    // Previous PC 
    input [31:0] pc_out_i ,
    // Next pc genrated (pc + 4)
    output reg [31:0] pc_next_o 
);

always @(*) begin
    pc_next_o = pc_out_i + 32'b100;
end

endmodule
