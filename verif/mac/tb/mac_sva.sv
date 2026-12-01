// ---------------------------------------------------------------------------
// Protocol / timing assertions for mac_rx_ctrl. Bound into every instance of
// mac_rx_ctrl (block-level and system-level testbenches).
// ---------------------------------------------------------------------------
module mac_sva #(parameter int BUSY_CYCLES = 7) (
  input logic               clk_i,
  input logic               rst_n_i,
  input logic               cmd_valid_i,
  input logic [2:0]         cmd_op_i,
  input logic               cmd_ready_o,
  input logic [31:0]        rdata_o,
  input logic               busy_o,
  input logic               pe_phase_o,
  input logic               done_flag,
  input logic signed [7:0]  pe_weight_o [0:3][0:3],
  input logic signed [7:0]  pe_act_o    [0:3]
);
  default clocking cb @(posedge clk_i); endclocking
  default disable iff (!rst_n_i);

  wire fire = cmd_valid_i && cmd_ready_o;
  wire go   = fire && (cmd_op_i == 3'b011);

  // ready is exactly the inverse of busy
  a_ready_not_busy: assert property (cmd_ready_o == !busy_o)
    else $error("MAC_SVA: cmd_ready_o (%0b) != !busy_o (%0b)", cmd_ready_o, busy_o);

  // an accepted GO keeps the array busy for exactly BUSY_CYCLES cycles
  a_go_busy_len: assert property (go |=> busy_o [*BUSY_CYCLES] ##1 !busy_o)
    else $error("MAC_SVA: busy window after MAC.GO is not %0d cycles", BUSY_CYCLES);

  // busy only ever rises because of a GO
  a_busy_rise_go: assert property ($rose(busy_o) |-> $past(go))
    else $error("MAC_SVA: busy_o rose without an accepted MAC.GO");

  // weights are latched by a single-cycle phase pulse right after GO
  a_go_phase:   assert property (go |=> pe_phase_o ##1 !pe_phase_o)
    else $error("MAC_SVA: pe_phase_o is not a one-cycle pulse after MAC.GO");
  a_phase_only: assert property (pe_phase_o |-> $past(go))
    else $error("MAC_SVA: pe_phase_o asserted without MAC.GO");

  // done rises together with busy falling; GO clears done
  a_done_on_fall: assert property ($fell(busy_o) |-> done_flag)
    else $error("MAC_SVA: done not set when busy fell");
  a_go_clr_done:  assert property (go |=> !done_flag)
    else $error("MAC_SVA: done not cleared by MAC.GO");

  // operand buffers must not change while the array is computing
  generate
    for (genvar r = 0; r < 4; r++) begin : g_r
      a_act_stable: assert property (busy_o && $past(busy_o) |-> $stable(pe_act_o[r]))
        else $error("MAC_SVA: activation %0d changed while busy", r);
      for (genvar c = 0; c < 4; c++) begin : g_c
        a_w_stable: assert property (busy_o && $past(busy_o) |-> $stable(pe_weight_o[r][c]))
          else $error("MAC_SVA: weight [%0d][%0d] changed while busy", r, c);
      end
    end
  endgenerate

  // no X on the core-facing outputs after reset
  a_no_x: assert property (!$isunknown({cmd_ready_o, busy_o, done_flag}))
    else $error("MAC_SVA: X on ready/busy/done");
  a_no_x_rdata: assert property (cmd_valid_i |-> !$isunknown(rdata_o))
    else $error("MAC_SVA: X on rdata_o");

  // coverage of interesting protocol scenarios
  c_go:            cover property (go);
  c_go_b2b:        cover property (go ##(BUSY_CYCLES+1) go);
  c_cmd_busy:      cover property (cmd_valid_i && busy_o && cmd_op_i != 3'b101);
  c_stat_busy:     cover property (cmd_valid_i && busy_o && cmd_op_i == 3'b101);
endmodule

bind mac_rx_ctrl mac_sva #(.BUSY_CYCLES(7)) u_mac_sva (.*);
