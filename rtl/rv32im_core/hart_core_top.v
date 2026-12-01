module hart_core_top (
    //universal
    input wire clk_i,
    input wire rst_n_i,
    //interrupt side 
    //input 
    input wire irq_i,
    input wire [31:0] isr_base_adr_i,
    input wire [31:0] pc_base_adr_i,
    //core side 
    //input 
    input wire [31:0] instruction_i,
    input wire [31:0] mem_read_data_i,
    input wire i_ahb_ready_i,
    input wire d_ahb_ready_i,
    //output 
    output wire [31:0] pc_curr_o,
    output wire [31:0] mem_addr_o,
    output wire [3:0] mem_mask_o,
    output wire [31:0] mem_write_data_o,
    output wire mem_wen_o,
    output wire mem_ren_o,
    output wire flush_fd_o,
    output wire flush_de_o,
    output wire flush_em_o,
    output wire [1:0] memtoreg_o,
    output wire [31:0] ex_out_o,
    output wire [31:0] ex_src_b_o,
    output wire alusrcb_ctrl_o,
    output wire aluf_zero_o,
    output wire aluf_carry_o,
    output wire pc_src_o,
    output wire [31:0] pc_adder_out_o,
    output wire [4:0] rs1_addr_o,
    output wire [4:0] rs2_addr_o,
    output wire [4:0] rd_addr_o,
    output wire [31:0] imm_sign_ext_o,
    output wire branch_inst_o,
    output wire jump_inst_o,
    output wire rb_wen_o
);

wire mret       ; 
reg  hart_id    ;

// Internal MAC Sideband Interface wires
wire        mac_cmd_valid;
wire [2:0]  mac_cmd_op;
wire [31:0] mac_cmd_data;
wire [11:0] mac_cmd_imm;
wire        mac_cmd_ready;
wire [31:0] mac_rdata;
wire        mac_busy;

core_top u_core_top (
    .clk_i(clk_i),
    .rst_n_i(rst_n_i),
    .instruction_i(instruction_i),
    .mem_read_data_i(mem_read_data_i),
    .i_ahb_ready_i(i_ahb_ready_i),
    .d_ahb_ready_i(d_ahb_ready_i),
    .hart_id_i(hart_id),
    .isr_base_adr_i(isr_base_adr_i),
    .pc_base_adr_i(pc_base_adr_i),
    .mem_write_data_o(mem_write_data_o),
    .pc_curr_o(pc_curr_o),
    .mem_addr_o(mem_addr_o),
    .mem_mask_o(mem_mask_o),
    .mret_o(mret),
    .mem_wen_o(mem_wen_o),
    .mem_ren_o(mem_ren_o),
    .flush_fd_o(flush_fd_o),
    .flush_de_o(flush_de_o),
    .flush_em_o(flush_em_o),
    .mac_cmd_valid_o(mac_cmd_valid),
    .mac_cmd_op_o(mac_cmd_op),
    .mac_cmd_data_o(mac_cmd_data),
    .mac_cmd_imm_o(mac_cmd_imm),
    .mac_cmd_ready_i(mac_cmd_ready),
    .mac_rdata_i(mac_rdata),
    .mac_busy_i(mac_busy),
    .memtoreg_o(memtoreg_o),
    .ex_out_o(ex_out_o),
    .ex_src_b_o(ex_src_b_o),
    .alusrcb_ctrl_o(alusrcb_ctrl_o),
    .aluf_zero_o(aluf_zero_o),
    .aluf_carry_o(aluf_carry_o),
    .pc_src_o(pc_src_o),
    .pc_adder_out_o(pc_adder_out_o),
    .rs1_addr_o(rs1_addr_o),
    .rs2_addr_o(rs2_addr_o),
    .rd_addr_o(rd_addr_o),
    .imm_sign_ext_o(imm_sign_ext_o),
    .branch_inst_o(branch_inst_o),
    .jump_inst_o(jump_inst_o),
    .rb_wen_o(rb_wen_o)
);

mac_unit_top u_mac_unit (
    .clk_i(clk_i),
    .rst_n_i(rst_n_i),
    .mac_cmd_valid_i(mac_cmd_valid),
    .mac_cmd_op_i(mac_cmd_op),
    .mac_cmd_data_i(mac_cmd_data),
    .mac_cmd_imm_i(mac_cmd_imm),
    .mac_cmd_ready_o(mac_cmd_ready),
    .mac_rdata_o(mac_rdata),
    .mac_busy_o(mac_busy)
);

localparam  ASLEEP          =   2'b00;
localparam  ACTIVE_HART0    =   2'b01;
localparam  ACTIVE_HART1    =   2'b10;

reg [1:0]  curr_state;
reg [1:0]  next_state;

always @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
        curr_state <= ASLEEP;
    end else begin
        curr_state <= next_state;
    end
end 

always @(*) begin 
    next_state = curr_state;
    case (curr_state)
        ASLEEP:begin
            next_state = ACTIVE_HART0;
        end
        ACTIVE_HART0:begin
            if (irq_i) begin
                next_state = ACTIVE_HART1;
            end
        end 
        ACTIVE_HART1:begin
            if (mret) begin 
                next_state = ACTIVE_HART0;
            end
        end 
        default: next_state = ASLEEP;
    endcase
end 

always @(*) begin
    hart_id = 1'b0;
    case(curr_state)
        ASLEEP:begin
            hart_id = 1'b0;
        end 
        ACTIVE_HART0:begin
            hart_id = 1'b0;
        end 
        ACTIVE_HART1:begin
            hart_id = 1'b1;
        end 
        default:begin
            hart_id = 1'b0;
        end 
    endcase
end
endmodule
