`timescale 1ns/1ps

module pc #(
    parameter HART_ID = 0
)(
    // basic signals 
    input wire clk_i,
    input wire [31:0] pc_next_i,
    input wire stall_pc_i ,
    input wire flush_pc_i ,
    input wire [31:0] isr_base_adr,
    input wire [31:0] pc_base_adr,
    output wire [31:0] pc_o
);

reg [31:0] pc ;

always @(posedge clk_i) begin
    if (flush_pc_i) begin
        if (HART_ID == 1'b0) begin
            pc <= pc_base_adr;
        end else if (HART_ID == 1'b1) begin
            pc <= isr_base_adr;
        end
    end else if (!stall_pc_i) begin
        pc <= pc_next_i;
    end
end

assign pc_o = pc ; 

endmodule
