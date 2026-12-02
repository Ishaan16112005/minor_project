`timescale 1ns/1ps

module core_top (
    //input 
    input wire clk_i,
    input wire rst_n_i,
    input wire [31:0] instruction_i,
    input wire [31:0] mem_read_data_i,
    input wire i_ahb_ready_i,
    input wire d_ahb_ready_i,
    input wire hart_id_i,
    input wire [31:0] isr_base_adr_i,
    input wire [31:0] pc_base_adr_i,
    //output 
    output wire [31:0] pc_curr_o,
    output wire [31:0] mem_addr_o,
    output wire [3:0] mem_mask_o,
    output wire [31:0] mem_write_data_o,
    output wire mret_o,
    output wire mem_wen_o,
    output wire mem_ren_o,
    output wire flush_fd_o,
    output wire flush_de_o,
    output wire flush_em_o,
    // MAC Sideband Interface
    output wire        mac_cmd_valid_o,
    output wire [2:0]  mac_cmd_op_o,
    output wire [31:0] mac_cmd_data_o,
    output wire [11:0] mac_cmd_imm_o,
    input  wire        mac_cmd_ready_i,
    input  wire [31:0] mac_rdata_i,
    input  wire        mac_busy_i,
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
`ifdef RVFI_DEBUG
    ,output wire rvfi_valid
    ,output reg [64:0] rvfi_order
    ,output wire [31:0] rvfi_insn
    ,output wire [31:0] rvfi_pc_rdata
    ,output wire [31:0] rvfi_pc_wdata
    ,output wire [4:0] rvfi_rs1_addr
    ,output wire [4:0] rvfi_rs2_addr
    ,output wire [31:0] rvfi_rs1_rdata
    ,output wire [31:0] rvfi_rs2_rdata
    ,output wire [4:0] rvfi_rd_addr
    ,output wire [31:0] rvfi_rd_wdata
    ,output wire [31:0] rvfi_mem_addr
    ,output wire [3:0] rvfi_mem_wmask
    ,output wire [31:0] rvfi_mem_rdata
    ,output wire [31:0] rvfi_mem_wdata
`endif
);

    // Fetch block outputs
    wire [31:0] pc_curr;
    wire [31:0] pc_plus4;
    
    // Decode block outputs
    wire [5:0] rb_raddr_a;
    wire [5:0] rb_raddr_b;
    wire [31:0] rb_data_a;
    wire [31:0] rb_data_b;
    wire rb_wen_de;
    wire [5:0] rb_waddr_de;
    wire alusrcb_ctrl;
    wire alu_en;
    wire [3:0] alu_funct;
    wire mac_ldw;
    wire mac_lda;
    wire mac_cfg;
    wire mac_go;
    wire mac_rdr;
    wire mac_stat;
    wire vpu_en;
    wire [2:0] vpu_op;
    wire [1:0] pc_addsrc;
    wire mem_wen;
    wire mem_ren;
    wire [2:0] lsu_ctrl;
    wire [1:0] memtoreg;
    wire jump_inst;
    wire branch_inst;
    wire load_inst;
    wire store_inst;
    wire [31:0] imm_sign_ext;
    wire illegal_instr;
    wire mret_dec;          // SYSTEM mret decoded in the decode stage
    wire mret_fire;         // mret actually leaving decode (hart switch)
    
    // Pipeline registers - FD stage
    wire [96:0] fdreg_out;
    wire hart_id_fd;
    wire [31:0] instr_fd;
    wire [31:0] pc_fd;
    wire [31:0] pc_next_fd;
    
    // Pipeline registers - DE stage
    wire [1:0] de_pc_addsrc;
    wire [207:0] dereg_out;
    wire [31:0] de_data_a;
    wire [31:0] de_data_b;
    wire [31:0] de_suimm;
    wire [5:0] de_rb_waddr;
    wire [31:0] de_pc;
    wire [31:0] de_pc_next;
    wire [5:0] de_rb_raddr_a;
    wire [5:0] de_rb_raddr_b;
    wire de_branch_inst;
    wire de_jump_inst;
    wire de_reg_wen;
    wire [1:0] de_memtoreg;
    wire [2:0] de_lsu_ctrl;
    wire de_load_inst;
    wire de_store_inst;
    wire de_alusrcb_ctrl;
    wire de_alu_en;
    wire [3:0] de_alu_funct;
    wire de_mac_ldw;
    wire de_mac_lda;
    wire de_mac_cfg;
    wire de_mac_go;
    wire de_mac_rdr;
    wire de_mac_stat;
    wire de_vpu_en;
    wire [2:0] de_vpu_op;
    wire de_mem_wen;
    wire de_mem_ren;
    wire ex_hart;           // hart that owns the instruction in execute
    
    // Pipeline registers - EM stage
    wire [143:0] emreg_out;
    wire [31:0] em_execute_data;
    wire [31:0] em_data_b;
    wire [31:0] em_pc_uimm;
    wire [5:0] em_rb_waddr;
    wire [31:0] em_pc_next;
    wire em_reg_wen;
    wire [1:0] em_memtoreg;
    wire [2:0] em_lsu_ctrl;
    wire em_load_inst;
    wire em_store_inst;
    wire em_mem_wen;
    wire em_mem_ren;
    
    // Pipeline registers - MW stage
    wire [136:0] mwreg_out;
    wire [31:0] mw_execute_data;
    wire [31:0] mw_mem_data;
    wire [31:0] mw_pc_uimm;
    wire [5:0] mw_rb_waddr;
    wire [31:0] mw_pc_next;
    wire mw_reg_wen;
    wire [1:0] mw_memtoreg;

    // Execute block outputs
    wire ex_mac_cmd_valid;
    wire [31:0] ex_out;
    wire pc_src;
    wire [31:0] pc_adder_out;
    wire aluf_zero;
    wire aluf_carry;
    
    // Memory block outputs
    wire [31:0] sign_mem_data;
    wire invalid_mem_access;
    wire [3:0] mem_mask;
    
    // Write-back block outputs
    wire [31:0] wb_reg_src;
    
    // forwarding support
    wire [31:0] em_right_data;

    // forwarding output 
    wire [31:0] ex_src_a ;
    wire [31:0] ex_src_b ;

    // Hazard unit outputs
    wire [1:0] forward_muxa;
    wire [1:0] forward_muxb;
    wire flush_fd_hz;       // FD flush requested by the hazard unit
    wire flush_fd;          // FD flush actually applied (hazard unit or mret)
    wire flush_de;
    wire flush_em;
    wire flush_mw;
    wire flush_pc;
    wire stall_fd;
    wire stall_de;
    wire stall_em;
    wire stall_mw;
    wire stall_pc;
    
`ifdef RVFI_DEBUG
    reg [31:0] rvfi_insn_de;
    reg [31:0] rvfi_insn_em;
    reg [31:0] rvfi_insn_mw;

    reg rvfi_valid_de;
    reg rvfi_valid_em;
    reg rvfi_valid_mw;

    reg [31:0] rvfi_pc_rdata_de;
    reg [31:0] rvfi_pc_rdata_em;
    reg [31:0] rvfi_pc_rdata_mw;

    reg [31:0] rvfi_pc_target_em;
    reg [31:0] rvfi_pc_target_mw;
    reg rvfi_pc_src_em;
    reg rvfi_pc_src_mw;

    reg [4:0] rvfi_rs1_addr_de;
    reg [4:0] rvfi_rs2_addr_de;
    reg [4:0] rvfi_rs1_addr_em;
    reg [4:0] rvfi_rs2_addr_em;
    reg [4:0] rvfi_rs1_addr_mw;
    reg [4:0] rvfi_rs2_addr_mw;

    reg [31:0] rvfi_rs1_rdata_de;
    reg [31:0] rvfi_rs2_rdata_de;
    reg [31:0] rvfi_rs1_rdata_em;
    reg [31:0] rvfi_rs2_rdata_em;
    reg [31:0] rvfi_rs1_rdata_mw;
    reg [31:0] rvfi_rs2_rdata_mw;

    reg [31:0] rvfi_mem_wdata_em;
    reg [31:0] rvfi_mem_wdata_mw;
    reg [3:0] rvfi_mem_wmask_mw;
`endif
    // ============================================
    // Block Instantiations
    // ============================================
    
    // Fetch Block Instance
    fetch_block u_fetch_block (
        .clk_i(clk_i),
        .pc_uimm_i(pc_adder_out),
        .stall_pc_i(stall_pc),
        .flush_pc_i(flush_pc),
        .pc_src_i(pc_src),
        .pc_src_hart_i(ex_hart),
        .hart_id_i(hart_id_i),
        .pc_base_adr_i(pc_base_adr_i),
        .isr_base_adr(isr_base_adr_i),
        .pc_curr_o(pc_curr),
        .pc_plus4_o(pc_plus4)
    );

    assign pc_curr_o = pc_curr ;

    // FD Pipeline Register Instance
    fd_reg u_fd_reg (
        .clk_i(clk_i),
        .instr_i(instruction_i),
        .pc_i(pc_curr),
        .pc_next_i(pc_plus4),
        .flush_fd_i(flush_fd),
        .stall_fd_i(stall_fd),
        .hart_id_i(hart_id_i),
        .fdreg_out_o(fdreg_out)
    );
    
    assign instr_fd = fdreg_out[31:0];
    assign pc_fd = fdreg_out[63:32];
    assign pc_next_fd = fdreg_out[95:64];
    assign hart_id_fd = fdreg_out[96];

    // Decode Block Instance
    decode_block u_decode_block (
        .clk_i(clk_i),
        .instr_i(instr_fd),
        .data_d_wb_i(wb_reg_src),
        .rb_wen_wb_i(mw_reg_wen),               
        .rb_waddr_wb_i(mw_rb_waddr),           
        .hart_id_i(hart_id_fd),
        .rb_wen_o(rb_wen_de),
        .rb_waddr_o(rb_waddr_de),
        .alusrcb_ctrl_o(alusrcb_ctrl),        
        .alu_en_o(alu_en),
        .alu_funct_o(alu_funct),
        .mac_ldw_o(mac_ldw),
        .mac_lda_o(mac_lda),
        .mac_cfg_o(mac_cfg),
        .mac_go_o(mac_go),
        .mac_rdr_o(mac_rdr),
        .mac_stat_o(mac_stat),
        .vpu_en_o(vpu_en),
        .vpu_op_o(vpu_op),
        .pc_addsrc_o(pc_addsrc),
        .mem_wen_o(mem_wen),
        .mem_ren_o(mem_ren),
        .lsu_ctrl_o(lsu_ctrl),
        .memtoreg_o(memtoreg),
        .jump_inst_o(jump_inst),
        .branch_inst_o(branch_inst),
        .load_inst_o(load_inst),
        .store_inst_o(store_inst),
        .imm_sign_ext_o(imm_sign_ext),
        .rb_data_a_o(rb_data_a),
        .rb_data_b_o(rb_data_b),
        .rb_raddr_a_o(rb_raddr_a),
        .rb_raddr_b_o(rb_raddr_b),
        .mret_o(mret_dec),
        .illegal_instr_o(illegal_instr)
    );
          
    // DE Pipeline Register Instance (placeholder)
    de_reg u_de_reg (
        .clk_i(clk_i),
        .data_a_i(rb_data_a),
        .data_b_i(rb_data_b),
        .suimm_i(imm_sign_ext),
        .rb_waddr_i(rb_waddr_de),
        .pc_curr_i(pc_fd),
        .pc_next_i(pc_next_fd),
        .rb_raddr_a_i(rb_raddr_a),
        .rb_raddr_b_i(rb_raddr_b),
        .branch_inst_i(branch_inst),
        .jump_inst_i(jump_inst),
        .reg_wen_i(rb_wen_de),
        .memtoreg_i(memtoreg),
        .lsu_ctrl_i(lsu_ctrl),
        .mem_wen_i(mem_wen),
        .mem_ren_i(mem_ren),
        .load_inst_i(load_inst),  
        .store_inst_i(store_inst),
        .alusrcb_ctrl_i(alusrcb_ctrl),
        .alu_en_i(alu_en),
        .alu_funct_i(alu_funct),       
        .mac_ldw_i(mac_ldw),
        .mac_lda_i(mac_lda),
        .mac_cfg_i(mac_cfg),
        .mac_go_i(mac_go),
        .mac_rdr_i(mac_rdr),
        .mac_stat_i(mac_stat),
        .vpu_en_i(vpu_en),
        .vpu_op_i(vpu_op),
        .flush_de_i(flush_de),
        .stall_de_i(stall_de),
        .pc_addsrc_i(pc_addsrc),
        .dereg_out_o(dereg_out)
    );
    
    // DE Pipeline Register
    assign de_mem_wen = dereg_out[207];
    assign de_mem_ren = dereg_out[206];
    assign de_pc_addsrc = dereg_out[205:204];
    assign de_pc_next = dereg_out[203:172];
    assign de_pc = dereg_out[171:140];
    assign de_rb_waddr = dereg_out[139:134];
    assign de_suimm = dereg_out[133:102];
    assign de_data_b = dereg_out[101:70];
    assign de_data_a = dereg_out[69:38];
    assign de_rb_raddr_b = dereg_out[37:32];
    assign de_rb_raddr_a = dereg_out[31:26];
    assign de_branch_inst = dereg_out[25];
    assign de_jump_inst = dereg_out[24];
    assign de_reg_wen = dereg_out[23];
    assign de_memtoreg = dereg_out[22:21];
    assign de_lsu_ctrl = dereg_out[20:18];
    assign de_load_inst = dereg_out[17];
    assign de_store_inst = dereg_out[16];
    assign de_alusrcb_ctrl = dereg_out[15];
    assign de_alu_en = dereg_out[14];
    assign de_alu_funct = dereg_out[13:10];
    assign de_mac_ldw = dereg_out[9];
    assign de_mac_lda = dereg_out[8];
    assign de_mac_cfg = dereg_out[7];
    assign de_mac_go  = dereg_out[6];
    assign de_mac_rdr = dereg_out[5];
    assign de_mac_stat= dereg_out[4];
    assign de_vpu_en  = dereg_out[3];
    assign de_vpu_op  = dereg_out[2:0];
    
    assign em_right_data = (em_memtoreg == 2'b00) ? em_execute_data : 
                           (em_memtoreg == 2'b10) ? em_pc_next:
                           (em_memtoreg == 2'b11) ? em_pc_uimm : 32'b0;
    //forwarding muxs 
    src_mux src_mux_a(
        .regbank_i(de_data_a),
        .forward_mem_i(em_right_data),
        .forward_wb_i(wb_reg_src),
        .mux_control_i(forward_muxa),
        .src_out_o(ex_src_a)
    );

    src_mux src_mux_b(
        .regbank_i(de_data_b),
        .forward_mem_i(em_right_data),
        .forward_wb_i(wb_reg_src),
        .mux_control_i(forward_muxb),
        .src_out_o(ex_src_b)
    );

    // Execute Block Instance
    execute_block u_execute_block (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .regsrc_a_i(ex_src_a),
        .regsrc_b_i(ex_src_b),
        .signext_uimm_i(de_suimm),
        .alu_en_i(de_alu_en),
        .branch_inst_i(de_branch_inst),
        .jump_inst_i(de_jump_inst),
        .alusrcb_ctrl_i(de_alusrcb_ctrl),
        .alu_funct_i(de_alu_funct),
        .pc_addsrc_i(de_pc_addsrc),
        .addsrc_pc_i(de_pc),
        .mac_ldw_i(de_mac_ldw),
        .mac_lda_i(de_mac_lda),
        .mac_cfg_i(de_mac_cfg),
        .mac_go_i(de_mac_go),
        .mac_rdr_i(de_mac_rdr),
        .mac_stat_i(de_mac_stat),
        .vpu_en_i(de_vpu_en),
        .vpu_op_i(de_vpu_op),
        .ex_out_o(ex_out),
        .pc_src_o(pc_src),
        .pc_adder_out_o(pc_adder_out),
        .aluf_zero_o(aluf_zero),
        .aluf_carry_o(aluf_carry),
        .mac_cmd_valid_o(ex_mac_cmd_valid),
        .mac_cmd_op_o(mac_cmd_op_o),
        .mac_cmd_data_o(mac_cmd_data_o),
        .mac_cmd_imm_o(mac_cmd_imm_o),
        .mac_cmd_ready_i(mac_cmd_ready_i),
        .mac_rdata_i(mac_rdata_i),
        .mac_busy_i(mac_busy_i)
    );
    
    // Hart that owns the instruction in execute (registers are {hart, reg})
    assign ex_hart = de_rb_waddr[5];

    // mret switches back to hart 0 only when it really leaves decode: not while
    // decode is stalled, not when an older taken branch squashes it, and never
    // on hart 0 (no-op). The hart-1 instruction fetched behind it is dropped.
    assign mret_fire = mret_dec & hart_id_fd & ~stall_fd & ~flush_de;
    assign mret_o    = mret_fire;
    assign flush_fd  = flush_fd_hz | mret_fire;

    // A MAC command is sent exactly once: on the cycle it leaves execute.
    assign mac_cmd_valid_o = ex_mac_cmd_valid & ~stall_em;

    // EM Pipeline Register Instance
    em_reg u_em_reg (
        .clk_i(clk_i),
        .execute_data_i(ex_out),
        .data_b_i(ex_src_b),
        .pc_uimm_i(pc_adder_out),
        .rb_waddr_i(de_rb_waddr),
        .pc_next_i(de_pc_next),
        .reg_wen_i(de_reg_wen),
        .memtoreg_i(de_memtoreg),
        .lsu_ctrl_i(de_lsu_ctrl),
        .mem_wen_i(de_mem_wen),
        .mem_ren_i(de_mem_ren),
        .load_inst_i(de_load_inst),
        .store_inst_i(de_store_inst),
        .flush_em_i(flush_em),
        .stall_em_i(stall_em),
        .emreg_out_o(emreg_out)
    );
    
    // EM Pipeline Register 
    assign em_mem_wen = emreg_out[143];
    assign em_mem_ren = emreg_out[142];
    assign em_pc_next = emreg_out[141:110];
    assign em_rb_waddr = emreg_out[109:104];
    assign em_pc_uimm = emreg_out[103:72];
    assign em_data_b = emreg_out[71:40];
    assign em_execute_data = emreg_out[39:8];
    assign em_reg_wen = emreg_out[7];
    assign em_memtoreg = emreg_out[6:5];
    assign em_lsu_ctrl = emreg_out[4:2];
    assign em_load_inst = emreg_out[1];
    assign em_store_inst = emreg_out[0];
    
    assign mem_write_data_o = em_data_b << {em_execute_data[1:0], 3'b000};
    assign mem_wen_o = em_mem_wen;
    assign mem_ren_o = em_mem_ren;

    // Memory Block Instance
    memory_block u_memory_block (
        .alu_ans_i(em_execute_data),
        .lsu_ctrl_i(em_lsu_ctrl),
        .load_inst_i(em_load_inst),
        .store_inst_i(em_store_inst),
        .mem_data_i(mem_read_data_i),
        .sign_mem_data_o(sign_mem_data),
        .mem_addr_o(mem_addr_o),
        .invalid_mem_access_o(invalid_mem_access),
        .mem_mask_o(mem_mask)
    );
    
    assign mem_mask_o = mem_mask;

    // MW Pipeline Register Instance
    mw_reg u_mw_reg (
        .clk_i(clk_i),
        .execute_data_i(em_execute_data),
        .mem_data_i(sign_mem_data),
        .pc_uimm_i(em_pc_uimm),
        .rb_waddr_i(em_rb_waddr),
        .pc_next_i(em_pc_next),
        .reg_wen_i(em_reg_wen),
        .memtoreg_i(em_memtoreg),
        .flush_mw_i(flush_mw),
        .stall_mw_i(stall_mw),
        .mwreg_out_o(mwreg_out)
    );
    
    // MW Pipeline Register 
    assign mw_pc_next = mwreg_out[136:105];
    assign mw_rb_waddr = mwreg_out[104:99];
    assign mw_pc_uimm = mwreg_out[98:67];
    assign mw_mem_data = mwreg_out[66:35];
    assign mw_execute_data = mwreg_out[34:3];
    assign mw_reg_wen = mwreg_out[2];
    assign mw_memtoreg = mwreg_out[1:0];
    
    // Write-back Block Instance
    write_back_mux u_write_back_mux (
        .alu_ans_i(mw_execute_data),
        .mem_data_i(mw_mem_data),
        .pc_next_i(mw_pc_next),
        .pc_uimm_i(mw_pc_uimm),
        .wb_mux_ctrl_i(mw_memtoreg),
        .wb_reg_src_o(wb_reg_src)
    );
    
    // Hazard Unit Instance
    hazard_unit u_hazard_unit (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rb_raddr_dec_a_i(rb_raddr_a),
        .rb_raddr_dec_b_i(rb_raddr_b),        
        .rb_raddr_a_i(de_rb_raddr_a),
        .rb_raddr_b_i(de_rb_raddr_b),
        .rb_waddr_mem_i(em_rb_waddr),
        .rb_waddr_wb_i(mw_rb_waddr),
        .rb_waddr_ex_i(de_rb_waddr),
        .rb_wen_mem_i(em_reg_wen),
        .rb_wen_wb_i(mw_reg_wen),
        .rb_wen_ex_i(de_reg_wen),
        // Any MAC command except STAT waits in execute while the array is busy
        .mac_stall_i((de_mac_ldw | de_mac_lda | de_mac_cfg | de_mac_go | de_mac_rdr) & mac_busy_i),
        // flush fetch / decode only if they hold the branching hart's instruction
        .jubr_flush_fd_i(pc_src & (hart_id_i  == ex_hart)),
        .jubr_flush_de_i(pc_src & (hart_id_fd == ex_hart)),
        .load_inst_i(de_load_inst),
        .invalid_mem_access_i(invalid_mem_access),
        .illegal_instr_i(illegal_instr),
        .i_ahb_ready_i(i_ahb_ready_i),
        .d_ahb_ready_i(d_ahb_ready_i),
        .forward_muxa_o(forward_muxa),
        .forward_muxb_o(forward_muxb),
        .flush_fd_o(flush_fd_hz),
        .flush_de_o(flush_de),
        .flush_em_o(flush_em),
        .flush_mw_o(flush_mw),
        .flush_pc_o(flush_pc),
        .stall_fd_o(stall_fd),
        .stall_de_o(stall_de),
        .stall_em_o(stall_em),
        .stall_mw_o(stall_mw),
        .stall_pc_o(stall_pc)
    );

    // Output assignments for LCU
    assign flush_fd_o = flush_fd;
    assign flush_de_o = flush_de;
    assign flush_em_o = flush_em;
    assign memtoreg_o = de_memtoreg;
    assign ex_out_o = ex_out;
    assign ex_src_b_o = ex_src_b;
    assign alusrcb_ctrl_o = de_alusrcb_ctrl;
    assign aluf_zero_o = aluf_zero;
    assign aluf_carry_o = aluf_carry;
    assign pc_src_o = pc_src;
    assign pc_adder_out_o = pc_adder_out;
    assign rs1_addr_o = de_rb_raddr_a[4:0];
    assign rs2_addr_o = de_rb_raddr_b[4:0];
    assign rd_addr_o = de_rb_waddr[4:0];
    assign imm_sign_ext_o = de_suimm;
    assign branch_inst_o = de_branch_inst;
    assign jump_inst_o = de_jump_inst;
    assign rb_wen_o = de_reg_wen;

`ifdef RVFI_DEBUG
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rvfi_valid_de <= 1'b0;
            rvfi_pc_rdata_de <= 32'b0;
            rvfi_rs1_addr_de <= 5'b0;
            rvfi_rs2_addr_de <= 5'b0;
            rvfi_rs1_rdata_de <= 32'b0;
            rvfi_rs2_rdata_de <= 32'b0;
            rvfi_insn_de <= 32'b0;
        end else begin
            if (flush_de) begin
                rvfi_valid_de <= 1'b0;
                rvfi_pc_rdata_de <= 32'b0;
                rvfi_rs1_addr_de <= 5'b0;
                rvfi_rs2_addr_de <= 5'b0;
                rvfi_rs1_rdata_de <= 32'b0;
                rvfi_rs2_rdata_de <= 32'b0;
                rvfi_insn_de <= 32'b0;
            end else if (!stall_de) begin
                rvfi_valid_de <= 1'b1;
                rvfi_pc_rdata_de <= pc_fd;
                rvfi_rs1_addr_de <= rb_raddr_a[4:0];
                rvfi_rs2_addr_de <= rb_raddr_b[4:0];
                rvfi_rs1_rdata_de <= rb_data_a;
                rvfi_rs2_rdata_de <= rb_data_b;
                rvfi_insn_de <= instr_fd;
            end
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rvfi_valid_em <= 1'b0;
            rvfi_pc_rdata_em <= 32'b0;
            rvfi_pc_target_em <= 32'b0;
            rvfi_pc_src_em <= 1'b0;
            rvfi_rs1_addr_em <= 5'b0;
            rvfi_rs2_addr_em <= 5'b0;
            rvfi_rs1_rdata_em <= 32'b0;
            rvfi_rs2_rdata_em <= 32'b0;
            rvfi_mem_wdata_em <= 32'b0;
            rvfi_insn_em <= 32'b0;
        end else begin
            if (flush_em) begin
                rvfi_valid_em <= 1'b0;
                rvfi_pc_rdata_em <= 32'b0;
                rvfi_pc_target_em <= 32'b0;
                rvfi_pc_src_em <= 1'b0;
                rvfi_rs1_addr_em <= 5'b0;
                rvfi_rs2_addr_em <= 5'b0;
                rvfi_rs1_rdata_em <= 32'b0;
                rvfi_rs2_rdata_em <= 32'b0;
                rvfi_mem_wdata_em <= 32'b0;
                rvfi_insn_em <= 32'b0;
            end else if (!stall_em) begin
                rvfi_valid_em <= rvfi_valid_de;
                rvfi_pc_rdata_em <= rvfi_pc_rdata_de;
                rvfi_pc_target_em <= pc_adder_out;
                rvfi_pc_src_em <= pc_src;
                rvfi_rs1_addr_em <= rvfi_rs1_addr_de;
                rvfi_rs2_addr_em <= rvfi_rs2_addr_de;
                rvfi_rs1_rdata_em <= rvfi_rs1_rdata_de;
                rvfi_rs2_rdata_em <= rvfi_rs2_rdata_de;
                rvfi_mem_wdata_em <= ex_src_b << {ex_out[1:0], 3'b000};
                rvfi_insn_em <= rvfi_insn_de;
            end
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rvfi_valid_mw <= 1'b0;
            rvfi_pc_rdata_mw <= 32'b0;
            rvfi_pc_target_mw <= 32'b0;
            rvfi_pc_src_mw <= 1'b0;
            rvfi_rs1_addr_mw <= 5'b0;
            rvfi_rs2_addr_mw <= 5'b0;
            rvfi_rs1_rdata_mw <= 32'b0;
            rvfi_rs2_rdata_mw <= 32'b0;
            rvfi_mem_wdata_mw <= 32'b0;
            rvfi_mem_wmask_mw <= 4'b0;
            rvfi_insn_mw <= 32'b0;
        end else begin
            if (flush_mw) begin
                rvfi_valid_mw <= 1'b0;
                rvfi_pc_rdata_mw <= 32'b0;
                rvfi_pc_target_mw <= 32'b0;
                rvfi_pc_src_mw <= 1'b0;
                rvfi_rs1_addr_mw <= 5'b0;
                rvfi_rs2_addr_mw <= 5'b0;
                rvfi_rs1_rdata_mw <= 32'b0;
                rvfi_rs2_rdata_mw <= 32'b0;
                rvfi_mem_wdata_mw <= 32'b0;
                rvfi_mem_wmask_mw <= 4'b0;
                rvfi_insn_mw <= 32'b0;
            end else if (!stall_mw) begin
                rvfi_valid_mw <= rvfi_valid_em;
                rvfi_pc_rdata_mw <= rvfi_pc_rdata_em;
                rvfi_pc_target_mw <= rvfi_pc_target_em;
                rvfi_pc_src_mw <= rvfi_pc_src_em;
                rvfi_rs1_addr_mw <= rvfi_rs1_addr_em;
                rvfi_rs2_addr_mw <= rvfi_rs2_addr_em;
                rvfi_rs1_rdata_mw <= rvfi_rs1_rdata_em;
                rvfi_rs2_rdata_mw <= rvfi_rs2_rdata_em;
                rvfi_mem_wdata_mw <= rvfi_mem_wdata_em;
                rvfi_mem_wmask_mw <= mem_mask;
                rvfi_insn_mw <= rvfi_insn_em;
            end
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rvfi_order <= 65'b0;
        end else if (rvfi_valid_mw && !stall_mw) begin
            rvfi_order <= rvfi_order + 1;
        end
    end

    // RVFI Assignments
    assign rvfi_valid = rvfi_valid_mw && !stall_mw;
    assign rvfi_insn = rvfi_valid_mw ? rvfi_insn_mw : 32'b0;
    assign rvfi_pc_rdata = rvfi_valid_mw ? rvfi_pc_rdata_mw : 32'b0;
    assign rvfi_pc_wdata = rvfi_valid_mw ? (rvfi_pc_src_mw ? rvfi_pc_target_mw : mw_pc_next) : 32'b0;
    assign rvfi_rs1_addr = rvfi_valid_mw ? rvfi_rs1_addr_mw : 5'b0;
    assign rvfi_rs2_addr = rvfi_valid_mw ? rvfi_rs2_addr_mw : 5'b0;
    assign rvfi_rs1_rdata = rvfi_valid_mw ? rvfi_rs1_rdata_mw : 32'b0;
    assign rvfi_rs2_rdata = rvfi_valid_mw ? rvfi_rs2_rdata_mw : 32'b0;
    assign rvfi_rd_addr = rvfi_valid_mw ? mw_rb_waddr[4:0] : 5'b0;
    assign rvfi_rd_wdata = rvfi_valid_mw ? wb_reg_src : 32'b0;
    assign rvfi_mem_addr = rvfi_valid_mw ? mw_execute_data : 32'b0;
    assign rvfi_mem_wmask = rvfi_valid_mw ? rvfi_mem_wmask_mw : 4'b0;
    assign rvfi_mem_rdata = rvfi_valid_mw ? mw_mem_data : 32'b0;
    assign rvfi_mem_wdata = rvfi_valid_mw ? (
        rvfi_mem_wdata_mw & {
            {8{rvfi_mem_wmask_mw[3]}},
            {8{rvfi_mem_wmask_mw[2]}},
            {8{rvfi_mem_wmask_mw[1]}},
            {8{rvfi_mem_wmask_mw[0]}}
        }
    ) : 32'b0;
`endif

endmodule
