`timescale 1ns/1ps

/**
fully combinatral decoder block 
**/
module decoder (
    // base inputs 
    input [31:0] instr ,            //instruction read from memory
    input [31:0] instr_alu_i ,        //same instruction to reduce the fanout 

    //Register bank
    output reg  rb_wen_o,
    output reg [4:0] rb_raddr_a_o,
    output reg [4:0] rb_raddr_b_o,
    output reg [4:0] rb_waddr_o,

    //ALU
    output reg  alusrcb_ctrl_o,
    output reg  alu_en_o,
    output reg  [3:0] alu_funct_o, // goes to alu decoder

    //MAC Custom Instructions (custom-0 opcode = 0001011)
    output reg  mac_ldw_o,         // MAC.LDW - load weight
    output reg  mac_lda_o,         // MAC.LDA - load activation
    output reg  mac_cfg_o,         // MAC.CFG - configure
    output reg  mac_go_o,          // MAC.GO  - start compute
    output reg  mac_rdr_o,         // MAC.RDR - read result
    output reg  mac_stat_o,        // MAC.STAT - read status
    
    // VPU Custom Instructions (custom-1 opcode = 0101011)
    output reg  vpu_en_o,          // VPU enable
    output reg  [2:0] vpu_op_o,    // VPU operation
    
    //Upper Immediates and pc operations 
    output reg [1:0] pc_addsrc_o,      //crucial signal for auipc and lui type operation 

    //from/to memmory/cache
    output reg  mem_wen_o,
    output reg  mem_ren_o,
    
    //load and store controler
    output reg  [2:0] lsu_ctrl_o,       //enable for load and store controler for half and word instruction 
    
    //Write reg source
    output reg  [1:0] memtoreg_o,

    //process flags 
    output reg  jump_inst_o,
    output reg  branch_inst_o,
    output reg  load_inst_o,  
    output reg  store_inst_o,

    //Immediates 
    output reg [31:0] imm_sign_ext_o,

    //Interupt Signals 
    output reg mret_o,

    //Illegal Instruction 
    output reg illegal_instr_o

);  
    reg [1:0] quadrant;
    reg [6:2] opcode;

    //Quadrant and oppcode Decoding 
    always @(*) begin
        quadrant = ({instr[1:0]});
        opcode = ({instr[6:2]});

        //deasserting every signal first 
        rb_wen_o = 1'b0;
        rb_raddr_a_o = 5'b0;
        rb_raddr_b_o = 5'b0;
        rb_waddr_o = 5'b0;
        mem_wen_o = 1'b0;
        mem_ren_o = 1'b0;
        alusrcb_ctrl_o = 1'b0;
        alu_en_o = 1'b0;
        alu_funct_o = 4'b0000;
        mac_ldw_o = 1'b0;
        mac_lda_o = 1'b0;
        mac_cfg_o = 1'b0;
        mac_go_o = 1'b0;
        mac_rdr_o = 1'b0;
        mac_stat_o = 1'b0;
        vpu_en_o = 1'b0;
        vpu_op_o = 3'b000;
        jump_inst_o = 1'b0;
        branch_inst_o = 1'b0;
        illegal_instr_o = 1'b0;
        lsu_ctrl_o = 3'b000;
        memtoreg_o = 2'b00;
        pc_addsrc_o = 2'b0;
        imm_sign_ext_o = 32'b0;
        load_inst_o = 1'b0;
        store_inst_o = 1'b0;
        mret_o = 1'b0;

        case(quadrant) // Quadrant 
            2'b11: begin // BASE ISA and M type extention 
                case (opcode) //opcode 
                    5'b01100: begin //R type (M extension removed)
                        rb_wen_o = 1'b1;
                        rb_raddr_a_o = ({instr[19:15]});
                        rb_raddr_b_o = ({instr[24:20]});
                        rb_waddr_o = ({instr[11:7]}); 
                        alu_funct_o = {{instr_alu_i[30]},{instr_alu_i[14:12]}};
                        alusrcb_ctrl_o = 1'b0;
                        memtoreg_o = 2'b00;
                        case ({instr_alu_i[25]})
                            1'b0:begin
                                alu_en_o = 1'b1;                          
                            end
                            default:illegal_instr_o = 1'b1;
                        endcase
                    end 
                    5'b01000: begin //S type
                        imm_sign_ext_o = { {20{instr[31]}}, instr[31:25], instr[11:7] }; 
                        if (instr[14:12] == 3'b000 || instr[14:12] == 3'b001 || instr[14:12] == 3'b010) begin
                            rb_raddr_a_o = ({instr[19:15]});
                            rb_raddr_b_o = ({instr[24:20]});
                            alusrcb_ctrl_o = 1'b1; 
                            alu_en_o = 1'b1;
                            alu_funct_o = 4'b0000;
                            lsu_ctrl_o = {instr[14:12]};
                            store_inst_o = 1'b1;
                            mem_wen_o = 1'b1; 
                        end else begin
                            illegal_instr_o = 1'b1;
                        end
                    end 
                    5'b11000: begin //B type
                        if (instr[14:12] == 3'b000 || instr[14:12] == 3'b001 || instr[14:12] == 3'b100 || instr[14:12] == 3'b101 || 
                            instr[14:12] == 3'b110 || instr[14:12] == 3'b111) begin
                            imm_sign_ext_o = { {19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0 };
                            rb_raddr_a_o = ({instr[19:15]});
                            rb_raddr_b_o = ({instr[24:20]});
                            alusrcb_ctrl_o = 1'b0;
                            alu_en_o = 1'b1;
                            alu_funct_o = {{1'b0},{instr_alu_i[14:12]}};
                            branch_inst_o = 1'b1;
                            memtoreg_o = 2'b10;                                // pc+4 output mux select
                            pc_addsrc_o = 2'b01;
                            rb_wen_o = 1'b0;                                  
                        end else begin
                            illegal_instr_o = 1'b1;
                        end
                    end
                    5'b00100: begin //I type
                        imm_sign_ext_o = {{20{instr[31]}}, instr[31:20]};
                        rb_wen_o = 1'b1;
                        rb_raddr_a_o = ({instr[19:15]});
                        rb_waddr_o = ({instr[11:7]});
                        alusrcb_ctrl_o = 1'b1;
                        alu_en_o = 1'b1;
                        memtoreg_o = 2'b00;                                 // ALU output mux select 
                        case ({instr[14:12]})
                            3'b001: begin 
                                illegal_instr_o = (instr[31:25] != 7'b0000000);
                                alu_funct_o = {{1'b0},{instr_alu_i[14:12]}};
                            end 
                            3'b101: begin 
                                alu_funct_o = {{instr_alu_i[30]},{instr_alu_i[14:12]}};
                                illegal_instr_o = ((instr[31:25] != 7'b0000000) && (instr[31:25] != 7'b0100000));
                            end
                            default: begin 
                                alu_funct_o = {{1'b0},{instr_alu_i[14:12]}};
                                illegal_instr_o = 1'b0;
                            end
                        endcase
                    end
                    5'b00000: begin // load type
                        imm_sign_ext_o = { {20{instr[31]}}, instr[31:20] }; 
                        if (instr[14:12] == 3'b000 || instr[14:12] == 3'b001 || instr[14:12] == 3'b010 ||
                            instr[14:12] == 3'b100 || instr[14:12] == 3'b101) begin
                            lsu_ctrl_o = ({instr[14:12]});
                            rb_wen_o = 1'b1;
                            rb_raddr_a_o = ({instr[19:15]});
                            rb_waddr_o = ({instr[11:7]});
                            alusrcb_ctrl_o = 1'b1;
                            alu_en_o = 1'b1;
                            alu_funct_o = 4'b0000;
                            mem_ren_o = 1'b1;
                            load_inst_o = 1'b1;
                            memtoreg_o = 2'b01;                             // mem output mux select
                        end else begin
                                illegal_instr_o = 1'b1;
                        end
                    end
                    5'b11011: begin //inst jal
                        imm_sign_ext_o = { {12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0 };
                        jump_inst_o = 1'b1;
                        pc_addsrc_o = 2'b01;
                        rb_wen_o = 1'b1;
                        rb_waddr_o = ({instr[11:7]});
                        memtoreg_o = 2'b10;                                
                    end 
                    5'b11001: begin //inst jalr
                        imm_sign_ext_o = {{20{instr[31]}}, instr[31:20]};
                        jump_inst_o = 1'b1;
                        rb_wen_o = 1'b1;
                        rb_waddr_o = ({instr[11:7]});
                        rb_raddr_a_o = ({instr[19:15]});
                        alusrcb_ctrl_o = 1'b1;
                        alu_en_o = 1'b1;
                        memtoreg_o = 2'b10;                                //pc+4 output mux select
                        pc_addsrc_o = 2'b11;
                    end 
                    5'b01101: begin //inst lui
                        imm_sign_ext_o = { instr[31:12], 12'b0 };
                        rb_wen_o = 1'b1;
                        rb_waddr_o = ({instr[11:7]});
                        memtoreg_o = 2'b11;
                        pc_addsrc_o = 2'b00; 
                    end 
                    5'b00101: begin //inst auipc
                        imm_sign_ext_o = { instr[31:12], 12'b0 };
                        rb_wen_o = 1'b1;
                        rb_waddr_o = ({instr[11:7]});
                        memtoreg_o = 2'b11;
                        pc_addsrc_o = 2'b01;
                    end
                    5'b11100: begin // SYSTEM
                        // Only the exact mret encoding ends an ISR. ebreak, ecall,
                        // CSR ops, ... are illegal, i.e. no-ops (no trap support).
                        if (instr == 32'h3020_0073) begin
                            mret_o = 1'b1;
                        end else begin
                            illegal_instr_o = 1'b1;
                        end
                    end 
                    5'b00010: begin // custom-0 (opcode = 0001011) - MAC instructions
                        rb_raddr_a_o = ({instr[19:15]});
                        imm_sign_ext_o = {{20{instr[31]}}, instr[31:20]};
                        case (instr[14:12]) // funct3
                            3'b000: begin // MAC.LDW - Load weight
                                mac_ldw_o = 1'b1;
                            end
                            3'b001: begin // MAC.LDA - Load activation
                                mac_lda_o = 1'b1;
                            end
                            3'b010: begin // MAC.CFG - Configure
                                mac_cfg_o = 1'b1;
                            end
                            3'b011: begin // MAC.GO - Start compute
                                mac_go_o = 1'b1;
                            end
                            3'b100: begin // MAC.RDR - Read result
                                mac_rdr_o = 1'b1;
                                rb_wen_o = 1'b1;
                                rb_waddr_o = ({instr[11:7]});
                                memtoreg_o = 2'b00;
                            end
                            3'b101: begin // MAC.STAT - Read status
                                mac_stat_o = 1'b1;
                                rb_wen_o = 1'b1;
                                rb_waddr_o = ({instr[11:7]});
                                memtoreg_o = 2'b00;
                            end
                            default: illegal_instr_o = 1'b1;
                        endcase
                    end
                    5'b01010: begin // custom-1 (opcode = 0101011) - VPU instructions
                        rb_raddr_a_o = ({instr[19:15]}); // rs1
                        rb_raddr_b_o = ({instr[24:20]}); // rs2
                        rb_waddr_o = ({instr[11:7]});    // rd
                        rb_wen_o = 1'b1;                 // writes to rd
                        memtoreg_o = 2'b00;              // ALU/VPU output
                        vpu_en_o = 1'b1;
                        vpu_op_o = instr[14:12];         // funct3 determines operation
                    end
                    default: begin
                        illegal_instr_o = 1'b1;
                    end
                endcase
            end
            default: begin
                illegal_instr_o = 1'b1;
            end
        endcase
    end
endmodule
