`timescale 1ns/1ps

module fetch_block (
    //Clk signal 
    input wire clk_i,
    //input 
    input wire [31:0] pc_uimm_i ,
    input wire stall_pc_i ,
    input wire flush_pc_i ,
    input wire pc_src_i ,
    input wire pc_src_hart_i ,      // hart of the jump/branch in execute
    //input hart 
    input wire hart_id_i,
    //input isr
    input wire [31:0] isr_base_adr,
    //base addr for pc
    input wire [31:0] pc_base_adr_i,
    //output 
    output wire [31:0] pc_curr_o, // goes to instr memory and pipeline register 
    output wire [31:0] pc_plus4_o
);

wire [31:0] pc_curr_hart_0 ;
wire [31:0] pc_curr_hart_1 ;
reg  [31:0] pc_next_0 ;
reg  [31:0] pc_next_1 ;
wire [31:0] pc_plus4;
wire [31:0] pc_curr ;
wire [31:0] pc_next ;

//Calcuates pc+4 
pc_incr pc_incr(
    .pc_out_i(pc_curr),
    .pc_next_o(pc_plus4)
);
//PC register 
pc #(   
    .HART_ID(1'b0)
)   u_pc_hart_0(
    .clk_i(clk_i),
    .pc_next_i(pc_next_0),
    .stall_pc_i(stall_pc_i),
    .flush_pc_i(flush_pc_i),
    .pc_base_adr(pc_base_adr_i),
    .pc_o(pc_curr_hart_0)
);

pc #(   
    .HART_ID(1'b1)
)   u_pc_hart_1(
    .clk_i(clk_i),
    .pc_next_i(pc_next_1),
    // Hart 1's PC is reloaded with isr_base every cycle hart 0 runs. That reload
    // must not be blocked by a hart-0 stall, or hart 1 can resume at a stale PC.
    .stall_pc_i(stall_pc_i & hart_id_i),
    .flush_pc_i(flush_pc_i),
    .isr_base_adr(isr_base_adr),
    .pc_o(pc_curr_hart_1)
);

pc_mux u_pc_hart_mux(
    .pc_s1_i(pc_curr_hart_0),
    .pc_s2_i(pc_curr_hart_1),
    .pc_src_i(hart_id_i),
    .pc_out_o(pc_curr)
);

// A taken jump/branch redirects the fetching hart only if it belongs to it.
// Instructions of the other hart can still be in flight after a hart switch.
wire redirect_own   = pc_src_i & (pc_src_hart_i == hart_id_i);
wire redirect_hart0 = pc_src_i & ~pc_src_hart_i;

// pc mux
pc_mux u_pc_src_mux(
    .pc_s1_i(pc_plus4),
    .pc_s2_i(pc_uimm_i),
    .pc_src_i(redirect_own),
    .pc_out_o(pc_next)
);

always @(*) begin
    pc_next_0 = pc_curr_hart_0 ;  // default: hold current value
    pc_next_1 = pc_curr_hart_1 ;  // default: hold current value
    case (hart_id_i)
        1'b0: begin
            pc_next_0 = pc_next ;
            // Continuously track the ISR base address while asleep. A hart-1
            // branch resolving after mret is dropped: hart 1 always restarts here.
            pc_next_1 = isr_base_adr ;
        end
        1'b1: begin
            pc_next_1 = pc_next ;
            // A hart-0 branch resolving after the switch updates hart 0's saved PC
            if (redirect_hart0) begin
                pc_next_0 = pc_uimm_i ;
            end
        end
        default: begin
            pc_next_0 = pc_curr_hart_0 ;
            pc_next_1 = pc_curr_hart_1 ;
        end
    endcase
end 

assign pc_curr_o = pc_curr ;
assign pc_plus4_o = pc_plus4 ;

endmodule
