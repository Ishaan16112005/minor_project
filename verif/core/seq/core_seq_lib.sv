// ---------------------------------------------------------------------------
// Core stimulus: random program generator + interrupt sequences
// (included in core_pkg)
// ---------------------------------------------------------------------------

// ===========================================================================
// rv_rand_program: constrained-random RV32I + MAC + VPU program
//
//   hart0 code @ pc_base : prologue (init x1..x28, x31 = data base)
//                          body    (random snippets)
//                          epilogue (store 1 to TOHOST, spin)
//   hart1 code @ isr_base: optional ISR (random body, mret, trap-guard)
//
// All control flow is forward-only, so every program terminates. Branch and
// jump targets always land on a snippet boundary. Register use:
//   x1..x28 random, x29/x30 scratch for snippets, x31 data base pointer.
// ===========================================================================
class rv_rand_program extends uvm_object;
  `uvm_object_utils(rv_rand_program)

  // knobs
  int unsigned n_body     = 400;
  int unsigned n_isr      = 30;
  bit          gen_isr    = 1'b0;
  int unsigned hazard_pct = 50;            // % of sources taken from recent destinations
  int unsigned w_alu_r = 20, w_alu_i = 20, w_upper = 4, w_load = 10, w_store = 8,
               w_branch = 8, w_jal = 3, w_jalr = 2, w_mac = 8, w_vpu = 6;
  logic [31:0] data_base     = 32'h0000_4000;
  logic [31:0] isr_data_base = 32'h0000_5000;

  typedef struct {
    logic [31:0] insn;
    bit          boundary;   // legal branch/jump target
    int          fix;        // 0 none, 1 branch, 2 jal, 3 jalr (auipc is the previous record)
    int          skip;       // target = skip-th boundary after this record
  } rec_t;

  local rec_t        recs[$];
  local logic [4:0]  recent[$];
  local bit          next_boundary;

  function new(string name = "rv_rand_program"); super.new(name); endfunction

  // ---------------- emit helpers ----------------
  local function void emit(logic [31:0] insn, int fix = 0, int skip = 0);
    rec_t r;
    r.insn = insn; r.fix = fix; r.skip = skip;
    r.boundary = next_boundary;
    next_boundary = 1'b0;
    recs.push_back(r);
  endfunction

  local function void snippet_start();
    next_boundary = 1'b1;
  endfunction

  local function void li(logic [4:0] rd, logic [31:0] v);
    logic [31:0] hi = (v + 32'h800) >> 12;
    logic [11:0] lo = v[11:0];
    if ($signed(v) >= -2048 && $signed(v) <= 2047)
      emit(enc_i(OPC_OPIMM, 3'b000, rd, 5'd0, lo));
    else begin
      emit(enc_u(OPC_LUI, rd, hi[19:0]));
      if (lo != 0) emit(enc_i(OPC_OPIMM, 3'b000, rd, rd, lo));
    end
  endfunction

  local function logic [4:0] src();
    if (recent.size() > 0 && $urandom_range(99) < hazard_pct)
      return recent[$urandom_range(recent.size() - 1)];
    return ($urandom_range(19) == 0) ? 5'd0 : 5'($urandom_range(1, 28));
  endfunction

  local function logic [4:0] dst();
    logic [4:0] d = ($urandom_range(24) == 0) ? 5'd0 : 5'($urandom_range(1, 28));
    recent.push_back(d);
    if (recent.size() > 3) void'(recent.pop_front());
    return d;
  endfunction

  local function logic [31:0] interesting32();
    case ($urandom_range(9))
      0: return 32'd0;
      1: return 32'd1;
      2: return 32'hFFFF_FFFF;
      3: return 32'h7FFF_FFFF;
      4: return 32'h8000_0000;
      5: return 32'($urandom_range(0, 255));
      6: return -32'($urandom_range(0, 255));
      default: return $urandom;
    endcase
  endfunction

  local function logic [11:0] imm12();
    case ($urandom_range(7))
      0: return 12'h000;
      1: return 12'hFFF;      // -1
      2: return 12'h7FF;
      3: return 12'h800;
      default: return 12'($urandom);
    endcase
  endfunction

  // VPU operand chosen from the regions that matter for the piecewise functions
  local function logic [31:0] vpu_operand();
    case ($urandom_range(11))
      0:  return -32'($urandom_range(513, 100000));
      1:  return -32'd512;
      2:  return -32'($urandom_range(257, 511));
      3:  return -32'd256;
      4:  return -32'($urandom_range(1, 255));
      5:  return 32'd0;
      6:  return 32'($urandom_range(1, 255));
      7:  return 32'd256;
      8:  return 32'($urandom_range(257, 511));
      9:  return 32'd512;
      10: return 32'($urandom_range(513, 100000));
      default: return $urandom;
    endcase
  endfunction

  // ---------------- snippets ----------------
  local function void gen_snippet(bit in_isr);
    int unsigned total = w_alu_r + w_alu_i + w_upper + w_load + w_store + w_branch +
                         w_jal + w_jalr + w_mac + w_vpu;
    int unsigned pick = $urandom_range(total - 1);
    logic [4:0] rd, rs1, rs2;
    logic [2:0] f3;
    snippet_start();
    if (pick < w_alu_r) begin
      f3 = $urandom;
      rs1 = src(); rs2 = src(); rd = dst();
      emit(enc_r(OPC_OP, f3, (f3 == 0 || f3 == 5) && $urandom_range(1) ? 7'h20 : 7'h00, rd, rs1, rs2));
      return;
    end
    pick -= w_alu_r;
    if (pick < w_alu_i) begin
      logic [11:0] imm = imm12();
      f3 = $urandom;
      if (f3 == 3'd1) imm = {7'h00, 5'($urandom)};
      if (f3 == 3'd5) imm = {$urandom_range(1) ? 7'h20 : 7'h00, 5'($urandom)};
      rs1 = src(); rd = dst();
      emit(enc_i(OPC_OPIMM, f3, rd, rs1, imm));
      return;
    end
    pick -= w_alu_i;
    if (pick < w_upper) begin
      rd = dst();
      emit(enc_u($urandom_range(1) ? OPC_LUI : OPC_AUIPC, rd, 20'($urandom)));
      return;
    end
    pick -= w_upper;
    if (pick < w_load) begin
      logic [2:0] f3s[5] = '{3'd0, 3'd1, 3'd2, 3'd4, 3'd5};
      int unsigned off;
      f3  = f3s[$urandom_range(4)];
      off = $urandom_range(0, 1023);
      off &= (f3 == 3'd2) ? ~3 : (f3[1:0] == 2'd1) ? ~1 : ~0;
      rd = dst();
      emit(enc_i(OPC_LOAD, f3, rd, 5'd31, 12'(off)));
      return;
    end
    pick -= w_load;
    if (pick < w_store) begin
      int unsigned off;
      f3  = $urandom_range(2);
      off = $urandom_range(0, 1023);
      off &= (f3 == 3'd2) ? ~3 : (f3 == 3'd1) ? ~1 : ~0;
      rs2 = src();
      emit(enc_s(f3, 5'd31, rs2, 12'(off)));
      return;
    end
    pick -= w_store;
    if (pick < w_branch) begin
      logic [2:0] f3s[6] = '{3'd0, 3'd1, 3'd4, 3'd5, 3'd6, 3'd7};
      rs1 = src(); rs2 = src();
      emit(enc_b(f3s[$urandom_range(5)], rs1, rs2, 13'd0), 1, $urandom_range(1, 6));
      return;
    end
    pick -= w_branch;
    if (pick < w_jal) begin
      rd = $urandom_range(2) ? dst() : 5'd0;
      emit(enc_j(rd, 21'd0), 2, $urandom_range(1, 6));
      return;
    end
    pick -= w_jal;
    if (pick < w_jalr) begin
      emit(enc_u(OPC_AUIPC, 5'd30, 20'd0));
      rd = $urandom_range(2) ? dst() : 5'd0;
      emit(enc_i(OPC_JALR, 3'b000, rd, 5'd30, 12'd0), 3, $urandom_range(1, 6));
      return;
    end
    pick -= w_jalr;
    if (pick < w_mac) begin
      int unsigned k = $urandom_range(99);
      if      (k < 30) emit(enc_mac(MAC_LDW,  5'd0, src(), 12'($urandom)));
      else if (k < 50) emit(enc_mac(MAC_LDA,  5'd0, src(), 12'($urandom)));
      else if (k < 60) emit(enc_mac(MAC_CFG,  5'd0, src(), 12'($urandom)));
      else if (k < 75) emit(enc_mac(MAC_GO,   5'd0, src(), 12'($urandom)));
      else if (k < 90) emit(enc_mac(MAC_RDR,  dst(), src(), 12'($urandom)));
      else             emit(enc_mac(MAC_STAT, dst(), src(), 12'($urandom)));
      return;
    end
    // VPU
    begin
      vpu_op_e op = vpu_op_e'($urandom_range(3));
      if ($urandom_range(1)) begin
        rs1 = 5'($urandom_range(1, 28));
        li(rs1, vpu_operand());
      end else rs1 = src();
      if (op == VPU_QUANT && $urandom_range(1)) begin
        rs2 = 5'($urandom_range(1, 28));
        li(rs2, {8'd0, 8'($urandom_range(0, 24)), 16'($urandom)});
      end else rs2 = src();
      rd = dst();
      emit(enc_vpu(op, rd, rs1, rs2));
    end
  endfunction

  // resolve forward branch / jump offsets
  local function void resolve(logic [31:0] origin);
    foreach (recs[i]) begin
      int t, seen;
      int from;
      logic [31:0] off;
      if (recs[i].fix == 0) continue;
      t = -1; seen = 0;
      for (int j = i + 1; j < recs.size(); j++) begin
        if (recs[j].boundary) begin
          seen++;
          t = j;
          if (seen == recs[i].skip) break;
        end
      end
      if (t < 0) `uvm_fatal("GEN", "no branch target found")
      from = (recs[i].fix == 3) ? i - 1 : i;
      off  = 32'(4 * (t - from));
      case (recs[i].fix)
        1: recs[i].insn = enc_b(recs[i].insn[14:12], recs[i].insn[19:15], recs[i].insn[24:20], off[12:0]);
        2: recs[i].insn = enc_j(recs[i].insn[11:7], off[20:0]);
        3: recs[i].insn = enc_i(OPC_JALR, 3'b000, recs[i].insn[11:7], 5'd30, off[11:0]);
      endcase
    end
  endfunction

  local function void flush_to(mem_model mem, logic [31:0] origin);
    resolve(origin);
    foreach (recs[i]) mem.write(origin + 4 * i, recs[i].insn, 4'hF, 1'b0);
  endfunction

  // ---------------- top level ----------------
  function void write_to(mem_model mem, logic [31:0] pc_base, logic [31:0] isr_base);
    // hart 0
    recs.delete(); recent.delete();
    snippet_start();
    for (int r = 1; r <= 28; r++) li(5'(r), interesting32());
    li(5'd31, data_base);
    for (int n = 0; n < n_body; n++) gen_snippet(1'b0);
    snippet_start();                                       // epilogue: TOHOST <- 1
    li(5'd30, 32'd1);
    li(5'd29, TOHOST);
    emit(enc_s(3'b010, 5'd29, 5'd30, 12'd0));
    emit(enc_j(5'd0, 21'd0));                              // spin
    if (recs.size() * 4 > isr_base - pc_base && gen_isr)
      `uvm_fatal("GEN", "hart0 program overlaps the ISR")
    flush_to(mem, pc_base);
    `uvm_info("GEN", $sformatf("hart0 program: %0d instructions at %08h", recs.size(), pc_base), UVM_LOW)

    // hart 1 (interrupt service routine)
    if (gen_isr) begin
      recs.delete(); recent.delete();
      snippet_start();
      li(5'd31, isr_data_base);
      for (int n = 0; n < n_isr; n++) gen_snippet(1'b1);
      snippet_start();
      emit(INSN_MRET);
      // never reached: anything retiring here after mret is a bug
      for (int k = 0; k < 4; k++) emit(enc_i(OPC_OPIMM, 3'b000, 5'd1, 5'd1, 12'd1));
      emit(enc_j(5'd0, 21'd0));
      flush_to(mem, isr_base);
      `uvm_info("GEN", $sformatf("ISR: %0d instructions at %08h", recs.size(), isr_base), UVM_LOW)
    end

    // random initial data
    for (int a = 0; a < 1024; a += 4) begin
      mem.write(data_base + a, $urandom, 4'hF, 1'b0);
      mem.write(isr_data_base + a, $urandom, 4'hF, 1'b0);
    end
  endfunction
endclass

// ===========================================================================
// Interrupt sequences
// ===========================================================================
class irq_rand_seq extends uvm_sequence #(irq_item);
  `uvm_object_utils(irq_rand_seq)
  int unsigned min_gap = 40, max_gap = 400;
  function new(string name = "irq_rand_seq"); super.new(name); endfunction
  task body();
    forever begin
      irq_item t = irq_item::type_id::create("t");
      start_item(t);
      if (!t.randomize() with { delay inside {[min_gap:max_gap]}; })
        `uvm_fatal("RAND", "irq_item randomize failed")
      finish_item(t);
    end
  endtask
endclass
