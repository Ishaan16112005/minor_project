// ---------------------------------------------------------------------------
// rv_pkg: shared definitions for the minor_project verification environments
//   - RV32I / custom-0 (MAC) / custom-1 (VPU) encodings and encoder helpers
//   - golden (reference) functions for the MAC array and the VPU
//   - a small disassembler for readable log messages
// ---------------------------------------------------------------------------
package rv_pkg;

  // ---------------- opcodes ----------------
  localparam logic [6:0] OPC_LUI    = 7'b0110111;
  localparam logic [6:0] OPC_AUIPC  = 7'b0010111;
  localparam logic [6:0] OPC_JAL    = 7'b1101111;
  localparam logic [6:0] OPC_JALR   = 7'b1100111;
  localparam logic [6:0] OPC_BRANCH = 7'b1100011;
  localparam logic [6:0] OPC_LOAD   = 7'b0000011;
  localparam logic [6:0] OPC_STORE  = 7'b0100011;
  localparam logic [6:0] OPC_OPIMM  = 7'b0010011;
  localparam logic [6:0] OPC_OP     = 7'b0110011;
  localparam logic [6:0] OPC_SYSTEM = 7'b1110011;
  localparam logic [6:0] OPC_MAC    = 7'b0001011;   // custom-0
  localparam logic [6:0] OPC_VPU    = 7'b0101011;   // custom-1

  // MAC funct3
  typedef enum logic [2:0] {
    MAC_LDW  = 3'b000,
    MAC_LDA  = 3'b001,
    MAC_CFG  = 3'b010,
    MAC_GO   = 3'b011,
    MAC_RDR  = 3'b100,
    MAC_STAT = 3'b101,
    MAC_RSV6 = 3'b110,
    MAC_RSV7 = 3'b111
  } mac_op_e;

  // VPU funct3
  typedef enum logic [2:0] {
    VPU_RELU  = 3'b000,
    VPU_SIGM  = 3'b001,
    VPU_QUANT = 3'b010,
    VPU_TANH  = 3'b011
  } vpu_op_e;

  // Number of cycles the MAC array stays busy after an accepted MAC.GO
  localparam int MAC_BUSY_CYCLES = 7;

  // mret encoding (SYSTEM, funct12 = 0x302)
  localparam logic [31:0] INSN_MRET = 32'h3020_0073;
  localparam logic [31:0] INSN_NOP  = 32'h0000_0013;

  // ---------------- encoders ----------------
  function automatic logic [31:0] enc_r(logic [6:0] opc, logic [2:0] f3, logic [6:0] f7,
                                        logic [4:0] rd, logic [4:0] rs1, logic [4:0] rs2);
    return {f7, rs2, rs1, f3, rd, opc};
  endfunction

  function automatic logic [31:0] enc_i(logic [6:0] opc, logic [2:0] f3,
                                        logic [4:0] rd, logic [4:0] rs1, logic [11:0] imm);
    return {imm, rs1, f3, rd, opc};
  endfunction

  function automatic logic [31:0] enc_s(logic [2:0] f3, logic [4:0] rs1, logic [4:0] rs2,
                                        logic [11:0] imm);
    return {imm[11:5], rs2, rs1, f3, imm[4:0], OPC_STORE};
  endfunction

  function automatic logic [31:0] enc_b(logic [2:0] f3, logic [4:0] rs1, logic [4:0] rs2,
                                        logic [12:0] imm);
    return {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], OPC_BRANCH};
  endfunction

  function automatic logic [31:0] enc_u(logic [6:0] opc, logic [4:0] rd, logic [19:0] imm);
    return {imm, rd, opc};
  endfunction

  function automatic logic [31:0] enc_j(logic [4:0] rd, logic [20:0] imm);
    return {imm[20], imm[10:1], imm[11], imm[19:12], rd, OPC_JAL};
  endfunction

  // MAC instruction immediates
  function automatic logic [11:0] mac_imm_ldw(int row, int col, int bsel);
    logic [11:0] imm = '0;
    imm[10:9] = row[1:0]; imm[7:6] = col[1:0]; imm[5:4] = bsel[1:0];
    return imm;
  endfunction
  function automatic logic [11:0] mac_imm_lda(int row, int bsel);
    logic [11:0] imm = '0;
    imm[10:9] = row[1:0]; imm[8:7] = bsel[1:0];
    return imm;
  endfunction
  function automatic logic [11:0] mac_imm_cfg(bit clear);
    logic [11:0] imm = '0;
    imm[9] = clear;
    return imm;
  endfunction
  function automatic logic [11:0] mac_imm_rdr(int col);
    logic [11:0] imm = '0;
    imm[10:9] = col[1:0];
    return imm;
  endfunction

  function automatic logic [31:0] enc_mac(mac_op_e op, logic [4:0] rd, logic [4:0] rs1, logic [11:0] imm);
    return enc_i(OPC_MAC, op, rd, rs1, imm);
  endfunction
  function automatic logic [31:0] enc_vpu(vpu_op_e op, logic [4:0] rd, logic [4:0] rs1, logic [4:0] rs2);
    return enc_r(OPC_VPU, op, 7'd0, rd, rs1, rs2);
  endfunction

  // ---------------- golden models ----------------
  // One MAC.GO: Y[c] = (clear ? 0 : Y[c]) + sum_r W[r][c] * x[r]   (32-bit wrap)
  function automatic void mac_compute(input  logic signed [7:0]  w [4][4],
                                      input  logic signed [7:0]  x [4],
                                      input  bit                 clear,
                                      ref    logic signed [31:0] y [4]);
    for (int c = 0; c < 4; c++) begin
      logic signed [31:0] acc = clear ? 32'sd0 : y[c];
      for (int r = 0; r < 4; r++)
        acc = acc + 32'(signed'(w[r][c]) * signed'(x[r]));
      y[c] = acc;
    end
  endfunction

  // VPU reference (written independently from vpu.v, from the README spec)
  function automatic logic [31:0] vpu_ref(logic [2:0] op, logic [31:0] a, logic [31:0] b);
    longint signed v = $signed(a);
    case (op)
      3'b000: return (v > 0) ? a : 32'd0;                                   // ReLU
      3'b001: begin                                                         // sigmoid Q24.8
        if (v >= 512)  return 32'd256;
        if (v <= -512) return 32'd0;
        return 32'((v >>> 2) + 128);
      end
      3'b010: begin                                                         // quantize
        longint signed scale = $signed(b[15:0]);
        int unsigned   sh    = b[23:16];
        longint signed prod  = v * scale;                                    // fits in 48 bits
        longint signed q     = (sh >= 63) ? ((prod < 0) ? -1 : 0) : (prod >>> sh);
        if (q > 127)  return 32'd127;
        if (q < -128) return 32'hFFFF_FF80;
        return 32'(q);
      end
      3'b011: begin                                                         // tanh Q24.8
        if (v >= 256)  return 32'd256;
        if (v <= -256) return 32'hFFFF_FF00;
        return a;
      end
      default: return 32'd0;
    endcase
  endfunction

  // ---------------- instruction classification (coverage) ----------------
  typedef enum {
    I_LUI, I_AUIPC, I_JAL, I_JALR,
    I_BEQ, I_BNE, I_BLT, I_BGE, I_BLTU, I_BGEU,
    I_LB, I_LH, I_LW, I_LBU, I_LHU, I_SB, I_SH, I_SW,
    I_ADDI, I_SLTI, I_SLTIU, I_XORI, I_ORI, I_ANDI, I_SLLI, I_SRLI, I_SRAI,
    I_ADD, I_SUB, I_SLL, I_SLT, I_SLTU, I_XOR, I_SRL, I_SRA, I_OR, I_AND,
    I_MRET,
    I_MAC_LDW, I_MAC_LDA, I_MAC_CFG, I_MAC_GO, I_MAC_RDR, I_MAC_STAT,
    I_VPU_RELU, I_VPU_SIGM, I_VPU_QUANT, I_VPU_TANH,
    I_OTHER
  } instr_e;

  function automatic instr_e classify(logic [31:0] i);
    logic [2:0] f3 = i[14:12];
    case (i[6:0])
      OPC_LUI:    return I_LUI;
      OPC_AUIPC:  return I_AUIPC;
      OPC_JAL:    return I_JAL;
      OPC_JALR:   return I_JALR;
      OPC_BRANCH: case (f3) 0: return I_BEQ; 1: return I_BNE; 4: return I_BLT;
                            5: return I_BGE; 6: return I_BLTU; 7: return I_BGEU;
                            default: return I_OTHER; endcase
      OPC_LOAD:   case (f3) 0: return I_LB; 1: return I_LH; 2: return I_LW;
                            4: return I_LBU; 5: return I_LHU; default: return I_OTHER; endcase
      OPC_STORE:  case (f3) 0: return I_SB; 1: return I_SH; 2: return I_SW;
                            default: return I_OTHER; endcase
      OPC_OPIMM:  case (f3) 0: return I_ADDI; 2: return I_SLTI; 3: return I_SLTIU;
                            4: return I_XORI; 6: return I_ORI; 7: return I_ANDI; 1: return I_SLLI;
                            5: return i[30] ? I_SRAI : I_SRLI; endcase
      OPC_OP:     case (f3) 0: return i[30] ? I_SUB : I_ADD; 1: return I_SLL; 2: return I_SLT;
                            3: return I_SLTU; 4: return I_XOR; 5: return i[30] ? I_SRA : I_SRL;
                            6: return I_OR; 7: return I_AND; endcase
      OPC_SYSTEM: return (i == INSN_MRET) ? I_MRET : I_OTHER;
      OPC_MAC:    case (f3) 0: return I_MAC_LDW; 1: return I_MAC_LDA; 2: return I_MAC_CFG;
                            3: return I_MAC_GO; 4: return I_MAC_RDR; 5: return I_MAC_STAT;
                            default: return I_OTHER; endcase
      OPC_VPU:    case (f3) 0: return I_VPU_RELU; 1: return I_VPU_SIGM; 2: return I_VPU_QUANT;
                            3: return I_VPU_TANH; default: return I_OTHER; endcase
      default:    return I_OTHER;
    endcase
    return I_OTHER;
  endfunction

  // ---------------- disassembler (for logs) ----------------
  function automatic string reg_name(logic [4:0] r);
    return $sformatf("x%0d", r);
  endfunction

  function automatic string disasm(logic [31:0] i);
    logic [6:0] opc = i[6:0];
    logic [2:0] f3  = i[14:12];
    logic [4:0] rd = i[11:7], rs1 = i[19:15], rs2 = i[24:20];
    int signed  imm_i = $signed(i[31:20]);
    int signed  imm_s = $signed({i[31:25], i[11:7]});
    int signed  imm_b = $signed({i[31], i[7], i[30:25], i[11:8], 1'b0});
    int signed  imm_j = $signed({i[31], i[19:12], i[20], i[30:21], 1'b0});
    string alu_r[8] = '{"add", "sll", "slt", "sltu", "xor", "srl", "or", "and"};
    string alu_i[8] = '{"addi", "slli", "slti", "sltiu", "xori", "srli", "ori", "andi"};
    string br[8]    = '{"beq", "bne", "b??", "b??", "blt", "bge", "bltu", "bgeu"};
    string ld[8]    = '{"lb", "lh", "lw", "l??", "lbu", "lhu", "l??", "l??"};
    string st[8]    = '{"sb", "sh", "sw", "s??", "s??", "s??", "s??", "s??"};
    string mac[8]   = '{"mac.ldw", "mac.lda", "mac.cfg", "mac.go", "mac.rdr", "mac.stat", "mac.?6", "mac.?7"};
    string vpu[8]   = '{"vpu.relu", "vpu.sigm", "vpu.quant", "vpu.tanh", "vpu.?4", "vpu.?5", "vpu.?6", "vpu.?7"};
    case (opc)
      OPC_LUI:    return $sformatf("lui %s,0x%0h", reg_name(rd), i[31:12]);
      OPC_AUIPC:  return $sformatf("auipc %s,0x%0h", reg_name(rd), i[31:12]);
      OPC_JAL:    return $sformatf("jal %s,%0d", reg_name(rd), imm_j);
      OPC_JALR:   return $sformatf("jalr %s,%0d(%s)", reg_name(rd), imm_i, reg_name(rs1));
      OPC_BRANCH: return $sformatf("%s %s,%s,%0d", br[f3], reg_name(rs1), reg_name(rs2), imm_b);
      OPC_LOAD:   return $sformatf("%s %s,%0d(%s)", ld[f3], reg_name(rd), imm_i, reg_name(rs1));
      OPC_STORE:  return $sformatf("%s %s,%0d(%s)", st[f3], reg_name(rs2), imm_s, reg_name(rs1));
      OPC_OPIMM: begin
        if (f3 == 3'b101 && i[30]) return $sformatf("srai %s,%s,%0d", reg_name(rd), reg_name(rs1), rs2);
        if (f3 == 3'b001 || f3 == 3'b101)
          return $sformatf("%s %s,%s,%0d", alu_i[f3], reg_name(rd), reg_name(rs1), rs2);
        return $sformatf("%s %s,%s,%0d", alu_i[f3], reg_name(rd), reg_name(rs1), imm_i);
      end
      OPC_OP: begin
        string m = alu_r[f3];
        if (i[30] && f3 == 3'b000) m = "sub";
        if (i[30] && f3 == 3'b101) m = "sra";
        return $sformatf("%s %s,%s,%s", m, reg_name(rd), reg_name(rs1), reg_name(rs2));
      end
      OPC_SYSTEM: return (i == INSN_MRET) ? "mret" : $sformatf("system 0x%08h", i);
      OPC_MAC:    return $sformatf("%s %s,%s,0x%03h", mac[f3], reg_name(rd), reg_name(rs1), i[31:20]);
      OPC_VPU:    return $sformatf("%s %s,%s,%s", vpu[f3], reg_name(rd), reg_name(rs1), reg_name(rs2));
      default:    return $sformatf(".word 0x%08h", i);
    endcase
  endfunction

endpackage
