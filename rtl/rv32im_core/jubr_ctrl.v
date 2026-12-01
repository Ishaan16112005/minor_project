`timescale 1ns/1ps

module jubr_ctrl (
    // jump and branch control signals 
    input branch_inst_i , 
    input jump_inst_i , 
    // zero signal from the 
    input aluf_zero_i ,
    //pc controler 
    output reg pc_src_o
);

always @(*) begin
    pc_src_o = 1'b0;
    if (jump_inst_i) begin
        pc_src_o = 1'b1;
    end else begin
        if (branch_inst_i && ~aluf_zero_i) pc_src_o = 1'b1;
        else pc_src_o = 1'b0;
    end
end
endmodule
