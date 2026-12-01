`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// MAC receive controller
//
// Sits between the RISC-V core and the 4x4 systolic PE array. It decodes the
// custom-0 MAC instructions, keeps the weight / activation / result buffers
// and sequences one compute pass of the array.
//
//  funct3  mnemonic   action                                     imm fields
//  ------  --------   ----------------------------------------   ---------------------------
//   000    MAC.LDW    W[row][col] <= byte(rs1)                   row=imm[10:9] col=imm[7:6] byte=imm[5:4]
//   001    MAC.LDA    X[row]      <= byte(rs1)                   row=imm[10:9] byte=imm[8:7]
//   010    MAC.CFG    clear_acc   <= imm[9]                      (1 = next GO starts from 0)
//   011    MAC.GO     run Y[col] = (clear ? 0 : Y[col]) + sum_row W[row][col]*X[row]
//   100    MAC.RDR    rd <= Y[row]                               row=imm[10:9]
//   101    MAC.STAT   rd <= {30'b0, done, busy}
// ---------------------------------------------------------------------------
module mac_rx_ctrl (
    input  logic               clk_i,
    input  logic               rst_n_i,

    // Core sideband interface
    input  logic               cmd_valid_i,
    input  logic [2:0]         cmd_op_i,      // funct3
    input  logic [31:0]        cmd_data_i,    // rs1 value from core
    input  logic [11:0]        cmd_imm_i,     // I-type immediate
    output logic               cmd_ready_o,
    output logic [31:0]        rdata_o,       // result for MAC.RDR / MAC.STAT (combinational)
    output logic               busy_o,        // high while the array is computing

    // PE array interface
    output logic               pe_phase_o,    // 1 = latch weights into PEs
    output logic signed [7:0]  pe_weight_o  [0:3][0:3],
    output logic signed [7:0]  pe_act_o     [0:3],
    output logic signed [31:0] pe_psum_in_o [0:3],
    input  logic signed [31:0] pe_psum_out_i[0:3]
);

    localparam int N = 4;

    // Number of cycles after weights are latched until the last column's
    // output is stable: N-1 hops for an activation to reach the last column
    // plus N-1 hops for the partial sum to reach the bottom row.
    localparam int LATENCY = 2*N - 2;

    localparam logic [2:0] OP_LDW  = 3'b000,
                           OP_LDA  = 3'b001,
                           OP_CFG  = 3'b010,
                           OP_GO   = 3'b011,
                           OP_RDR  = 3'b100,
                           OP_STAT = 3'b101;

    // Buffers
    logic signed [7:0]  weight_buf [0:N-1][0:N-1];
    logic signed [7:0]  act_buf    [0:N-1];
    logic signed [31:0] result_buf [0:N-1];

    logic clear_acc;
    logic done_flag;

    typedef enum logic { IDLE, RUN } state_t;
    state_t     state;
    logic [3:0] compute_cycle;

    // Command field extraction
    wire [1:0] row_sel     = cmd_imm_i[10:9];
    wire [1:0] col_sel     = cmd_imm_i[7:6];
    wire [1:0] ldw_byte    = cmd_imm_i[5:4];
    wire [1:0] lda_byte    = cmd_imm_i[8:7];
    wire [7:0] ldw_value   = cmd_data_i[ldw_byte*8 +: 8];
    wire [7:0] lda_value   = cmd_data_i[lda_byte*8 +: 8];
    wire       cmd_fire    = cmd_valid_i && (state == IDLE);

    // Drive the PE array straight from the buffers
    always_comb begin
        for (int r = 0; r < N; r++) begin
            for (int c = 0; c < N; c++)
                pe_weight_o[r][c] = weight_buf[r][c];
            pe_act_o[r]     = act_buf[r];
            pe_psum_in_o[r] = clear_acc ? 32'sd0 : result_buf[r];   // accumulate onto old result
        end
    end

    // Read-back is combinational so the core sees it in the same EX cycle
    always_comb begin
        if (cmd_op_i == OP_STAT) rdata_o = {30'd0, done_flag, busy_o};
        else                     rdata_o = result_buf[row_sel];
    end

    assign cmd_ready_o = (state == IDLE);

    always_ff @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            for (int r = 0; r < N; r++) begin
                for (int c = 0; c < N; c++)
                    weight_buf[r][c] <= '0;
                act_buf[r]    <= '0;
                result_buf[r] <= '0;
            end
            clear_acc     <= 1'b1;
            done_flag     <= 1'b0;
            state         <= IDLE;
            compute_cycle <= '0;
            busy_o        <= 1'b0;
            pe_phase_o    <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    pe_phase_o <= 1'b0;
                    if (cmd_fire) begin
                        case (cmd_op_i)
                            OP_LDW: weight_buf[row_sel][col_sel] <= ldw_value;
                            OP_LDA: act_buf[row_sel]             <= lda_value;
                            OP_CFG: clear_acc                    <= cmd_imm_i[9];
                            OP_GO: begin
                                state         <= RUN;
                                compute_cycle <= '0;
                                busy_o        <= 1'b1;
                                done_flag     <= 1'b0;
                                pe_phase_o    <= 1'b1;   // PEs latch weights on next edge
                            end
                            OP_RDR, OP_STAT: ;           // pure reads, see rdata_o
                            default: ;
                        endcase
                    end
                end

                RUN: begin
                    pe_phase_o    <= 1'b0;
                    compute_cycle <= compute_cycle + 1'b1;
                    if (compute_cycle == 4'(LATENCY)) begin
                        for (int c = 0; c < N; c++)
                            result_buf[c] <= pe_psum_out_i[c];
                        state     <= IDLE;
                        busy_o    <= 1'b0;
                        done_flag <= 1'b1;
                        clear_acc <= 1'b0;               // later GOs accumulate until CFG sets it again
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
