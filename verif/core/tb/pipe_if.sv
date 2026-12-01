// Read-only probes of pipeline control signals, used by coverage only
interface pipe_if (input logic clk, input logic rst_n);
  logic [1:0]  fwd_a, fwd_b;
  logic        stall_pc, stall_fd, stall_mw;
  logic        flush_fd, flush_de;
  logic        pc_src;
  logic        load_inst_ex;
  logic        mac_stall;
  logic        mac_busy;
  logic        mac_valid;
  logic [2:0]  mac_op;
  logic        i_ready, d_ready;
  logic        irq;
  logic [1:0]  hart_state;
  logic        mret;
  logic        hart_ex;     // hart of the instruction in execute
  logic        hart_id;     // hart currently fetching

  clocking mon_cb @(posedge clk);
    default input #1step;
    input fwd_a, fwd_b, stall_pc, stall_fd, stall_mw, flush_fd, flush_de, pc_src, load_inst_ex,
          mac_stall, mac_busy, mac_valid, mac_op, i_ready, d_ready, irq, hart_state, mret,
          hart_ex, hart_id, rst_n;
  endclocking
endinterface
