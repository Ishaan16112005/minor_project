`timescale 1ns/1ps

module fd_reg (
    //basic signals 
    input clk_i,
    //
    input [31:0] instr_i,
    input [31:0] pc_i,
    input [31:0] pc_next_i,
    //control 
    input flush_fd_i,
    input stall_fd_i,
    //hart signal
    input hart_id_i,
    //output
    output [96:0] fdreg_out_o
);

reg [96:0] fd_reg ;

always @(posedge clk_i ) begin
    if (flush_fd_i) begin
        fd_reg <= 97'b0;
    end else if (!stall_fd_i) begin
        fd_reg <= {hart_id_i,pc_next_i,pc_i,instr_i} ;
    end
end

assign fdreg_out_o = fd_reg ;
endmodule
