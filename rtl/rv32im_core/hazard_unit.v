`timescale 1ns/1ps

 module hazard_unit (
    //clock and rst
    input clk_i,
    input rst_n_i,
    // RA1 and RA2 from decode stage 
    input [5:0] rb_raddr_dec_a_i ,
    input [5:0] rb_raddr_dec_b_i ,     
    // RA1 and RA2 form excute stage
    input [5:0] rb_raddr_a_i ,
    input [5:0] rb_raddr_b_i ,
    // destination address from memory stage and write back stage
    input [5:0] rb_waddr_mem_i ,
    input [5:0] rb_waddr_wb_i ,
    input [5:0] rb_waddr_ex_i ,
    // enable for memory
    input rb_wen_ex_i ,
    input rb_wen_mem_i ,
    input rb_wen_wb_i ,
    // MAC stall: a MAC command (other than MAC.STAT) is in execute while the array is busy
    input mac_stall_i,
    //ahb ready
    input i_ahb_ready_i,
    input d_ahb_ready_i,
    // taken jump/branch in execute: flush fetch / decode only if they hold
    // an instruction of the same hart as the branch (see core_top)
    input jubr_flush_fd_i,
    input jubr_flush_de_i,
    // load inst
    input load_inst_i, // from mem stage
    // invalid / error
    input invalid_mem_access_i,
    input illegal_instr_i,
    // forward outputing
    output reg [1:0] forward_muxa_o,
    output reg [1:0] forward_muxb_o,
    //flush and stall outputing
    output reg flush_fd_o,
    output reg flush_de_o,
    output reg flush_em_o,
    output reg flush_mw_o,
    output reg flush_pc_o,
    output reg stall_fd_o,
    output reg stall_de_o,
    output reg stall_em_o,
    output reg stall_mw_o,
    output reg stall_pc_o
);

always @(*) begin
    forward_muxa_o = 2'b00; 
    
    if (rb_wen_mem_i && (rb_waddr_mem_i[4:0] != 5'd0) && (rb_waddr_mem_i == rb_raddr_a_i)) begin
        forward_muxa_o = 2'b01;
    end

    else if (rb_wen_wb_i && (rb_waddr_wb_i[4:0] != 5'd0) && (rb_waddr_wb_i == rb_raddr_a_i)) begin
        forward_muxa_o = 2'b10;
    end
end

always @(*) begin
    forward_muxb_o = 2'b00; 
    
    if (rb_wen_mem_i && (rb_waddr_mem_i[4:0] != 5'd0) && (rb_waddr_mem_i == rb_raddr_b_i)) begin
        forward_muxb_o = 2'b01;
    end
    else if (rb_wen_wb_i && (rb_waddr_wb_i[4:0] != 5'd0) && (rb_waddr_wb_i == rb_raddr_b_i)) begin
        forward_muxb_o = 2'b10;
    end
end

always @(*)begin
    if(!rst_n_i)begin
        stall_pc_o = 1'b0; stall_fd_o = 1'b0; stall_de_o = 1'b0; stall_em_o = 1'b0; stall_mw_o = 1'b0;
        flush_pc_o = 1'b1; flush_fd_o = 1'b1; flush_de_o = 1'b1; flush_em_o = 1'b1; flush_mw_o = 1'b1;
    end else begin
        stall_pc_o = 1'b0; stall_fd_o = 1'b0; stall_de_o = 1'b0; stall_em_o = 1'b0; stall_mw_o = 1'b0;
        flush_pc_o = 1'b0; flush_fd_o = 1'b0; flush_de_o = 1'b0; flush_em_o = 1'b0; flush_mw_o = 1'b0;
        // Non-blocking MAC: the core keeps running during MAC.GO and only stalls
        // when another MAC command (LDW/LDA/CFG/GO/RDR) reaches execute while busy.
        // A bus wait state or MAC stall freezes the whole pipeline. Flushes must
        // be suppressed while frozen: the pipeline registers give flush priority
        // over stall, so a branch or load-use bubble resolved during the freeze
        // would otherwise discard the instruction in execute while the PC holds.
        // The pending branch/load-use condition is re-evaluated after the stall.
        if (mac_stall_i == 1'b1 || ~i_ahb_ready_i || ~d_ahb_ready_i) begin
            stall_pc_o = 1'b1;
            stall_fd_o = 1'b1;
            stall_de_o = 1'b1;
            stall_em_o = 1'b1;
            stall_mw_o = 1'b1;
        end else begin
            if (load_inst_i && rb_wen_ex_i && (rb_waddr_ex_i[4:0] != 5'd0) && ((rb_waddr_ex_i == rb_raddr_dec_a_i) || (rb_waddr_ex_i == rb_raddr_dec_b_i))) begin
                stall_pc_o = 1'b1;
                stall_fd_o = 1'b1;
                flush_de_o = 1'b1;
            end
            if (jubr_flush_fd_i) begin
                flush_fd_o = 1'b1;
            end
            if (jubr_flush_de_i) begin
                flush_de_o = 1'b1;
            end
        end
    end
end

endmodule
