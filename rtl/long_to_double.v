//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:        long_to_double.v
// Description: 64-bit Integer to IEEE 754 Double-Precision Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/05  Initial release
//*****************************************************************************

module long_to_double
#(
   parameter PIPELINE = 0
)
(
   input         clock,
   input         reset,
   input  [63:0] long_i,
   input         valid_i,
   output        ready_o,
   output [63:0] double_o,
   output        valid_o,
   input         ready_i
);

generate
   if (PIPELINE) begin : gen_pipeline
      // Pipeline stages: S0->S1(log2)->S2(clz)->S3(exp/shift)->S4(shift)->S5(output)
      // Stage S0: Input capture
      reg        s0_valid;
      reg        s0_sign;
      reg [63:0] s0_abs;
      reg        s0_is_zero;

      // Stage S1: Log2 calculation
      reg        s1_valid;
      reg        s1_sign;
      reg [63:0] s1_abs;
      reg        s1_is_zero;
      reg [5:0]  s1_log2;

      // Stage S2: CLZ calculation
      reg        s2_valid;
      reg        s2_sign;
      reg [63:0] s2_abs;
      reg        s2_is_zero;
      reg [6:0]  s2_clz;

      // Stage S3: Exponent and shift amount
      reg        s3_valid;
      reg        s3_sign;
      reg [63:0] s3_abs;
      reg        s3_is_zero;
      reg [10:0] s3_exp;
      reg [5:0]  s3_shift_amount;
      reg        s3_shift_left;

      // Stage S4: Execute shift
      reg        s4_valid;
      reg        s4_sign;
      reg        s4_is_zero;
      reg [10:0] s4_exp;
      reg [51:0] s4_mantissa;

      // Stage S5: Output
      reg        s5_valid;
      reg [63:0] s5_result;

      // Combinational log2 input
      wire [63:0] s0_abs_comb;
      wire [5:0]  s0_log2_out;

      assign s0_abs_comb = long_i[63] ? (~long_i + 1'b1) : long_i;

      log2 #(.DATA_WIDTH(64)) u_log2 (
         .data_i (s0_abs_comb),
         .log2_o (s0_log2_out)
      );

      assign ready_o = ready_i || !valid_o;
      assign valid_o = s5_valid;
      assign double_o = s5_result;

      always @(posedge clock) begin
         if (reset) begin
            s0_valid <= 1'b0;
            s0_sign <= 1'b0;
            s0_abs <= 64'd0;
            s0_is_zero <= 1'b1;
            s1_valid <= 1'b0;
            s1_sign <= 1'b0;
            s1_abs <= 64'd0;
            s1_is_zero <= 1'b1;
            s1_log2 <= 6'd0;
            s2_valid <= 1'b0;
            s2_sign <= 1'b0;
            s2_abs <= 64'd0;
            s2_is_zero <= 1'b1;
            s2_clz <= 7'd0;
            s3_valid <= 1'b0;
            s3_sign <= 1'b0;
            s3_abs <= 64'd0;
            s3_is_zero <= 1'b1;
            s3_exp <= 11'd0;
            s3_shift_amount <= 6'd0;
            s3_shift_left <= 1'b0;
            s4_valid <= 1'b0;
            s4_sign <= 1'b0;
            s4_is_zero <= 1'b1;
            s4_exp <= 11'd0;
            s4_mantissa <= 52'd0;
            s5_valid <= 1'b0;
            s5_result <= 64'd0;
         end else if (ready_i || !valid_o) begin
            // Stage S0: Input capture
            s0_valid <= valid_i;
            s0_sign <= long_i[63];
            s0_abs <= s0_abs_comb;
            s0_is_zero <= ~|long_i;

            // Stage S1: Log2 calculation
            s1_valid <= s0_valid;
            s1_sign <= s0_sign;
            s1_abs <= s0_abs;
            s1_is_zero <= s0_is_zero;
            s1_log2 <= s0_log2_out;

            // Stage S2: CLZ calculation
            s2_valid <= s1_valid;
            s2_sign <= s1_sign;
            s2_abs <= s1_abs;
            s2_is_zero <= s1_is_zero;
            s2_clz <= s1_is_zero ? 7'd64 : (7'd63 - {1'b0, s1_log2});

            // Stage S3: Exponent and shift amount
            s3_valid <= s2_valid;
            s3_sign <= s2_sign;
            s3_abs <= s2_abs;
            s3_is_zero <= s2_is_zero;
            if (!s2_is_zero) begin
               s3_exp <= 11'd1023 + {5'd0, s2_clz} - 11'd1;
               s3_shift_left <= (s2_clz > 7'd11);
               s3_shift_amount <= (s2_clz > 7'd11) ?
                                 (s2_clz - 7'd11) :
                                 (7'd11 - s2_clz);
            end else begin
               s3_exp <= 11'd0;
               s3_shift_amount <= 6'd0;
               s3_shift_left <= 1'b0;
            end

            // Stage S4: Execute shift
            s4_valid <= s3_valid;
            s4_sign <= s3_sign;
            s4_is_zero <= s3_is_zero;
            s4_exp <= s3_exp;
            if (s3_valid && !s3_is_zero) begin
               if (s3_shift_left)
                  s4_mantissa <= s3_abs[51:0] << s3_shift_amount;
               else
                  s4_mantissa <= {s3_abs >> s3_shift_amount}[51:0];
            end else begin
               s4_mantissa <= 52'd0;
            end

            // Stage S5: Output packing
            s5_valid <= s4_valid;
            s5_result <= (s4_valid && !s4_is_zero && |s4_exp) ?
                         {s4_sign, s4_exp, s4_mantissa} : 64'd0;
         end
      end
   end
   else begin : gen_fsm
      // STATE MACHINE MODE
      localparam IDLE         = 3'd0,
                 CONVERT_0    = 3'd1,
                 CONVERT_1    = 3'd2,
                 CONVERT_2    = 3'd3,
                 ROUND        = 3'd4,
                 PACK         = 3'd5,
                 DONE         = 3'd6;

      reg [2:0]   state;
      reg [63:0]  input_reg;
      reg [63:0]  value;
      reg [52:0]  mantissa;
      reg [10:0]  remainder;
      reg [10:0]  exponent;
      reg         sign;
      reg         guard_bit;
      reg         round_bit;
      reg         sticky_bit;
      reg [63:0]  result;
      reg         result_valid;

      assign ready_o = (state == IDLE) ? 1'b1 : 1'b0;
      assign valid_o = result_valid;
      assign double_o = result;

      always @(posedge clock) begin
         if (reset) begin
            state <= IDLE;
            input_reg <= 64'd0;
            result_valid <= 1'b0;
            result <= 64'd0;
         end else begin
            if (result_valid && ready_i) begin
               result_valid <= 1'b0;
            end

            case (state)
               IDLE: begin
                  if (ready_o && valid_i) begin
                     input_reg <= long_i;
                     state <= CONVERT_0;
                  end
               end

               CONVERT_0: begin
                  if (input_reg == 64'd0) begin
                     sign <= 1'b0;
                     mantissa <= 53'd0;
                     exponent <= -11'd1023;
                     state <= PACK;
                  end else begin
                     value <= input_reg[63] ? (~input_reg + 1'b1) : input_reg;
                     sign <= input_reg[63];
                     state <= CONVERT_1;
                  end
               end

               CONVERT_1: begin
                  exponent <= 11'd63;
                  mantissa <= value[63:11];
                  remainder <= value[10:0];
                  state <= CONVERT_2;
               end

               CONVERT_2: begin
                  if (!mantissa[52]) begin
                     exponent <= exponent - 1'b1;
                     mantissa <= mantissa << 1;
                     mantissa[0] <= remainder[10];
                     remainder <= remainder << 1;
                  end else begin
                     guard_bit <= remainder[10];
                     round_bit <= remainder[9];
                     sticky_bit <= |remainder[8:0];
                     state <= ROUND;
                  end
               end

               ROUND: begin
                  if (guard_bit && (round_bit || sticky_bit || mantissa[0])) begin
                     mantissa <= mantissa + 1'b1;
                     if (mantissa == 53'h1fffffffffffff) begin
                        exponent <= exponent + 1'b1;
                     end
                  end
                  state <= PACK;
               end

               PACK: begin
                  result[51:0] <= mantissa[51:0];
                  result[62:52] <= exponent + 11'd1023;
                  result[63] <= sign;
                  state <= DONE;
               end

               DONE: begin
                  result_valid <= 1'b1;
                  if (result_valid && ready_i) begin
                     result_valid <= 1'b0;
                     state <= IDLE;
                  end
               end

               default: state <= IDLE;
            endcase
         end
      end
   end
endgenerate

endmodule
