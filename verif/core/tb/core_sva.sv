// ---------------------------------------------------------------------------
// Pipeline / bus assertions for core_top (bound into the DUT)
// ---------------------------------------------------------------------------
module core_sva (
  input logic        clk_i,
  input logic        rst_n_i,
  input logic [31:0] pc_curr_o,
  input logic [31:0] mem_addr_o,
  input logic [3:0]  mem_mask_o,
  input logic        mem_wen_o,
  input logic        mem_ren_o,
  input logic        mac_cmd_valid_o,
  input logic [2:0]  mac_cmd_op_o,
  input logic        mac_cmd_ready_i,
  input logic [31:0] de_pc,
  input logic        stall_em,
  input logic        stall_mw,
  input logic        flush_fd,
  input logic        flush_de,
  input logic        flush_em,
  input logic        flush_mw
);
  default clocking cb @(posedge clk_i); endclocking
  default disable iff (!rst_n_i);

  a_pc_known:      assert property (!$isunknown(pc_curr_o))
    else $error("CORE_SVA: pc_curr_o is X");
  a_wen_ren_excl:  assert property (!(mem_wen_o && mem_ren_o))
    else $error("CORE_SVA: mem_wen_o and mem_ren_o both high");
  a_addr_aligned:  assert property ((mem_wen_o || mem_ren_o) |-> mem_addr_o[1:0] == 2'b00)
    else $error("CORE_SVA: unaligned data address 0x%08h", mem_addr_o);
  a_wen_has_mask:  assert property (mem_wen_o |-> mem_mask_o != 4'b0000)
    else $error("CORE_SVA: write strobe with empty byte mask (addr 0x%08h)", mem_addr_o);

  // The core must never present a MAC command the accelerator would drop
  // (only MAC.STAT may be issued while busy)
  a_mac_ready:     assert property (mac_cmd_valid_o && mac_cmd_op_o != 3'b101 |-> mac_cmd_ready_i)
    else $error("CORE_SVA: MAC op %0d issued while accelerator not ready", mac_cmd_op_o);
  // ...and must send each MAC instruction exactly once
  a_mac_once:      assert property (mac_cmd_valid_o |=> !(mac_cmd_valid_o && $stable(de_pc) && !$past(stall_em)))
    else $error("CORE_SVA: MAC command for pc 0x%08h sent twice", de_pc);
  a_mac_not_stalled: assert property (mac_cmd_valid_o |-> !stall_em)
    else $error("CORE_SVA: MAC command sent while execute is stalled");

  // a frozen pipeline must not flush (instruction would be lost)
  a_no_flush_in_stall: assert property (stall_mw |-> !(flush_fd || flush_de || flush_em || flush_mw))
    else $error("CORE_SVA: flush while the pipeline is frozen");
endmodule

bind core_top core_sva u_core_sva (.*);
