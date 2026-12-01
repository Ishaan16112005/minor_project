// ---------------------------------------------------------------------------
// MAC sequence library (included in mac_pkg)
// ---------------------------------------------------------------------------

// Base sequence with one helper task per command
class mac_base_seq extends uvm_sequence #(mac_item);
  `uvm_object_utils(mac_base_seq)
  logic [31:0] last_rdata;
  int unsigned max_wait = 0;     // random idle cycles inserted before each command

  function new(string name = "mac_base_seq");
    super.new(name);
  endfunction

  task send(mac_op_e op, logic [31:0] data = $urandom, logic [11:0] imm = '0,
            bit ignore_ready = 1'b0);
    mac_item t = mac_item::type_id::create("t");
    start_item(t);
    if (!t.randomize()) `uvm_fatal("RAND", "mac_item randomize failed")
    t.op           = op;
    t.data         = data;
    t.imm          = imm;
    t.ignore_ready = ignore_ready;
    t.wait_cycles  = (max_wait == 0) ? 0 : $urandom_range(max_wait);
    finish_item(t);
    last_rdata = t.rdata;
  endtask

  // value goes into a random byte lane; the other lanes carry random junk
  task ldw(int r, int c, logic [7:0] v, int bsel = -1);
    logic [31:0] d = $urandom;
    if (bsel < 0) bsel = $urandom_range(3);
    d[bsel*8 +: 8] = v;
    send(MAC_LDW, d, mac_imm_ldw(r, c, bsel) | 12'($urandom) & 12'h90F);   // junk in unused imm bits
  endtask

  task lda(int r, logic [7:0] v, int bsel = -1);
    logic [31:0] d = $urandom;
    if (bsel < 0) bsel = $urandom_range(3);
    d[bsel*8 +: 8] = v;
    send(MAC_LDA, d, mac_imm_lda(r, bsel) | 12'($urandom) & 12'h87F);
  endtask

  task cfg(bit clear);   send(MAC_CFG, $urandom, mac_imm_cfg(clear));  endtask
  task go();             send(MAC_GO);                                 endtask
  task rdr(int c);       send(MAC_RDR, $urandom, mac_imm_rdr(c));      endtask
  task stat();           send(MAC_STAT);                               endtask

  task wait_done(int max_polls = 50);
    for (int i = 0; i < max_polls; i++) begin
      stat();
      if (!last_rdata[0]) return;           // not busy: done, or nothing pending after a reset
    end
    `uvm_error("SEQ", "MAC never reported done")
  endtask

  task read_all();
    for (int c = 0; c < 4; c++) rdr(c);
  endtask

  // load a full W matrix and x vector, commands in random order
  task load_all(logic signed [7:0] w [4][4], logic signed [7:0] x [4]);
    int order[$];
    for (int i = 0; i < 20; i++) order.push_back(i);
    order.shuffle();
    foreach (order[k]) begin
      if (order[k] < 16) ldw(order[k] / 4, order[k] % 4, w[order[k] / 4][order[k] % 4]);
      else               lda(order[k] - 16, x[order[k] - 16]);
    end
  endtask

  function void rand_operands(ref logic signed [7:0] w [4][4], ref logic signed [7:0] x [4],
                              input int corner_pct = 20);
    foreach (w[r, c]) w[r][c] = pick8(corner_pct);
    foreach (x[r])    x[r]    = pick8(corner_pct);
  endfunction

  function logic signed [7:0] pick8(int corner_pct);
    if ($urandom_range(99) < corner_pct) begin
      logic signed [7:0] corners[5] = '{-128, -1, 0, 1, 127};
      return corners[$urandom_range(4)];
    end
    return $urandom;
  endfunction
endclass

// Known operands, one GO, read back all results
class mac_smoke_seq extends mac_base_seq;
  `uvm_object_utils(mac_smoke_seq)
  function new(string name = "mac_smoke_seq"); super.new(name); endfunction

  task body();
    logic signed [7:0] w [4][4];
    logic signed [7:0] x [4] = '{1, 2, 3, 4};
    foreach (w[r, c]) w[r][c] = r * 4 + c + 1;
    load_all(w, x);
    cfg(1);
    go();
    wait_done();
    read_all();          // expected Y = {90, 100, 110, 120}
    // second pass with negative activations, accumulate on top
    x = '{-1, -2, -3, -4};
    for (int r = 0; r < 4; r++) lda(r, x[r]);
    go();
    read_all();          // RDR waits for the array (driver holds until ready)
  endtask
endclass

// Random operands, random clear/accumulate, random read timing
class mac_rand_seq extends mac_base_seq;
  `uvm_object_utils(mac_rand_seq)
  int unsigned n_iter = 50;
  function new(string name = "mac_rand_seq"); super.new(name); endfunction

  task body();
    logic signed [7:0] w [4][4];
    logic signed [7:0] x [4];
    for (int it = 0; it < n_iter; it++) begin
      max_wait = ($urandom_range(3) == 0) ? 4 : 0;
      if (it == 0 || $urandom_range(3) == 0) begin
        rand_operands(w, x);
        load_all(w, x);
      end else begin
        repeat ($urandom_range(1, 6)) begin               // partial update
          if ($urandom_range(1)) ldw($urandom_range(3), $urandom_range(3), pick8(20));
          else                   lda($urandom_range(3), pick8(20));
        end
      end
      if ($urandom_range(2) == 0) cfg($urandom_range(1));
      go();
      case ($urandom_range(2))
        0: wait_done();                                   // poll status
        1: repeat ($urandom_range(1, 4)) stat();          // poll a little, then read (stalls)
        2: ;                                              // read immediately (stalls)
      endcase
      repeat ($urandom_range(1, 4)) rdr($urandom_range(3));
    end
    read_all();
  endtask
endclass

// Fully random command stream (incl. reserved funct3 encodings)
class mac_raw_rand_seq extends mac_base_seq;
  `uvm_object_utils(mac_raw_rand_seq)
  int unsigned n_items = 1500;
  function new(string name = "mac_raw_rand_seq"); super.new(name); endfunction

  task body();
    repeat (n_items) begin
      mac_item t = mac_item::type_id::create("t");
      start_item(t);
      if (!t.randomize()) `uvm_fatal("RAND", "mac_item randomize failed")
      finish_item(t);
    end
    read_all();
  endtask
endclass

// Extreme operands: products of -128/127, all-ones, zeros, sign mixes
class mac_corner_seq extends mac_base_seq;
  `uvm_object_utils(mac_corner_seq)
  function new(string name = "mac_corner_seq"); super.new(name); endfunction

  task body();
    logic signed [7:0] w [4][4];
    logic signed [7:0] x [4];
    logic signed [7:0] wv[6] = '{-128, 127, -128, 0, -1, 127};
    logic signed [7:0] xv[6] = '{-128, 127, 127, -128, -1, -128};
    for (int p = 0; p < 6; p++) begin
      foreach (w[r, c]) w[r][c] = wv[p];
      foreach (x[r])    x[r]    = xv[p];
      load_all(w, x);
      cfg(1);
      go();
      read_all();
      go();              // accumulate the same products a second time
      read_all();
    end
    // checkerboard of extremes
    foreach (w[r, c]) w[r][c] = ((r + c) % 2) ? -128 : 127;
    foreach (x[r])    x[r]    = (r % 2) ? 127 : -128;
    load_all(w, x);
    cfg(1); go(); read_all();
    // exercise every byte lane of the data bus for both load commands
    for (int b = 0; b < 4; b++) begin
      for (int r = 0; r < 4; r++) begin
        lda(r, 8'(r + b + 1), b);
        for (int c = 0; c < 4; c++) ldw(r, c, 8'(r - c - b), b);
      end
      cfg(1); go(); read_all();
    end
  endtask
endclass

// Clear vs accumulate semantics of MAC.CFG
class mac_accum_seq extends mac_base_seq;
  `uvm_object_utils(mac_accum_seq)
  function new(string name = "mac_accum_seq"); super.new(name); endfunction

  task body();
    logic signed [7:0] w [4][4];
    logic signed [7:0] x [4];
    rand_operands(w, x);
    load_all(w, x);
    go();                          // first GO after reset: clear_acc reset value is 1
    read_all();
    repeat (12) begin              // accumulate chain
      if ($urandom_range(1)) lda($urandom_range(3), pick8(30));
      go();
      rdr($urandom_range(3));
    end
    read_all();
    cfg(0);                        // explicit accumulate
    go(); read_all();
    cfg(1); cfg(0);                // last CFG wins
    go(); read_all();
    cfg(0); cfg(1);
    go(); read_all();
    cfg(1);
    go(); go(); read_all();        // clear applies only to the first GO
  endtask
endclass

// Commands issued while the array is busy must be ignored by the controller
class mac_busy_cmd_seq extends mac_base_seq;
  `uvm_object_utils(mac_busy_cmd_seq)
  function new(string name = "mac_busy_cmd_seq"); super.new(name); endfunction

  task body();
    logic signed [7:0] w [4][4];
    logic signed [7:0] x [4];
    repeat (10) begin
      rand_operands(w, x);
      load_all(w, x);
      cfg($urandom_range(1));
      go();
      repeat ($urandom_range(2, 6)) begin
        case ($urandom_range(4))
          0: send(MAC_LDW, $urandom, 12'($urandom), 1'b1);
          1: send(MAC_LDA, $urandom, 12'($urandom), 1'b1);
          2: send(MAC_CFG, $urandom, 12'($urandom), 1'b1);
          3: send(MAC_GO,  $urandom, 12'($urandom), 1'b1);
          4: stat();
        endcase
      end
      read_all();
      go();                        // must reuse the original W/x
      read_all();
    end
  endtask
endclass
