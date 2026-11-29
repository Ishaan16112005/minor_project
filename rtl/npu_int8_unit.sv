module npu_int8_unit #(
    parameter width = 32,
    parameter acc   = 32
) (
    input logic clk,
    input logic rst_n,
    input logic cmd_valid,
    input logic [2:0] cmd_func3,
    input logic acc_clear,
    input logic [width-1:0] op_a,
    input logic [width-1:0] op_b,
    output logic [width-1:0] result_out,
    output logic signed [acc-1:0] acc_out,
    output logic result_valid
);

  logic signed [7:0] a0, a1, a2, a3;
  logic signed [7:0] b0, b1, b2, b3;

  assign a0 = op_a[7:0];
  assign a1 = op_a[15:8];
  assign a2 = op_a[23:16];
  assign a3 = op_a[31:24];

  assign b0 = op_b[7:0];
  assign b1 = op_b[15:8];
  assign b2 = op_b[23:16];
  assign b3 = op_b[31:24];

  logic signed [15:0] p0, p1, p2, p3;
  logic signed [acc-1:0] dot4_sum;

  assign p0 = a0 * b0;
  assign p1 = a1 * b1;
  assign p2 = a2 * b2;
  assign p3 = a3 * b3;

  assign dot4_sum = {{(acc-16){p0[15]}}, p0} + 
                      {{(acc-16){p1[15]}}, p1} +
                      {{(acc-16){p2[15]}}, p2} + 
                      {{(acc-16){p3[15]}}, p3};


  logic [7:0] r0, r1, r2, r3;
  logic [31:0] relu_sat8_word;

  function automatic logic [7:0] relu_clamp_int8(input logic signed [7:0] val);
    if (val <= 8'sd0) relu_clamp_int8 = 8'sd0;
    else if (val > 8'sd127) relu_clamp_int8 = 8'sd127;
    else relu_clamp_int8 = val;
  endfunction

  assign r0 = relu_clamp_int8(a0);
  assign r1 = relu_clamp_int8(a1);
  assign r2 = relu_clamp_int8(a2);
  assign r3 = relu_clamp_int8(a3);

  assign relu_sat8_word = {r3, r2, r1, r0};

  logic signed [acc-1:0] acc_q, acc_next;
  logic signed [data-1:0] res_next;
  logic valid_next;

  always @(*) begin
    acc_next   = acc_q;
    res_next   = {data{1'b0}};
    valid_next = 1'b0;

    if (acc_clear) begin
      acc_next = {acc{1'b0}};
    end

    if (cmd_valid) begin
      valid_next = 1'b1;
      case (cmd_func3)
        3'b000: begin
          res_next = dot4_sum[data-1:0];
        end

        3'b001: begin
          acc_next = (acc_clear ? {ACC_W{1'b0}} : acc_q) + dot4_sum;
          res_next = dot4_sum[data-1:0];
        end

        3'b010: begin
          res_next = relu_sat8_word;
        end

        default: begin
          res_next = {DATA_W{1'b0}};
        end
      endcase
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      acc_q        <= {ACC_W{1'b0}};
      result_out   <= {DATA_W{1'b0}};
      result_valid <= 1'b0;
    end else begin
      acc_q        <= acc_next;
      result_out   <= res_next;
      result_valid <= valid_next;
    end
  end

  assign acc_out = acc_q;

endmodule


