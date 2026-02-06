//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:        double_to_long.v
// Description: IEEE 754 Double-Precision to 64-bit Integer Converter
//              PIPELINE=1: 4-cycle pipeline with full handshaking
//              PIPELINE=0: State machine, variable latency, minimal resources
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Initial release
//*****************************************************************************

module double_to_long
#(
   parameter PIPELINE            = 0   // 0=State machine, 1=Pipeline
)
(
  // Clock & Reset
  input                          clock,
  input                          reset,

  // AXI-Stream-like Handshake
  // Inputs
  input  [63:0]                  double_i,   // IEEE 754 double input
  input                          valid_i,   // Input valid
  output                         ready_o,   // Ready for input

  // Outputs
  output [63:0]                  long_o,     // 64-bit integer output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//*****************************************************************************
// IEEE 754 Double Precision Format
//*****************************************************************************
//
// +-------+------------+--------------------+
// | sign  |  exponent  |     fraction       |
// |   1   |     11     |        52          |
// +-------+------------+--------------------+
//  63       62-52          51-0
//
// Value Calculation:
//   Normalized:  (-1)^sign * 2^(exponent-1023) * (1.fraction)
//   Denormalized: (-1)^sign * 2^(-1022) * (0.fraction)
//
// Conversion to Integer:
//   exp_unbiased < 0:   result = 0 (underflow)
//   exp_unbiased > 63:  result = 0x8000000000000000 (overflow)
//   Otherwise: shift mantissa right by (63 - exp_unbiased) bits
//
generate
   //*****************************************************************************
   // PIPELINE MODE: 4-cycle latency with full handshaking
   // Uses barrel shifter for single-cycle conversion
   //*****************************************************************************
   if (PIPELINE) begin : gen_pipeline
      reg  [3:0]    valid_pipe;

      // Stage 0
      reg           sign_s0;
      reg  [11:0]   exp_unbiased_s0;
      reg           is_zero_denormal_s0;
      reg           is_nan_s0;
      reg           is_inf_s0;
      reg  [52:0]   mantissa_s0;

      // Stage 1
      reg           sign_s1;
      reg           is_overflow_s1;
      reg           is_underflow_s1;
      reg  [5:0]    shift_s1;
      reg           is_zero_denormal_s1;
      reg  [63:0]   mantissa_s1;

      // Stage 2
      reg           sign_s2;
      reg           is_overflow_s2;
      reg           is_underflow_s2;
      reg           is_zero_denormal_s2;
      reg  [63:0]   shifted_s2;

      // Stage 3
      reg  [63:0]   result_s3;

      assign ready_o = ready_i || !valid_o;
      assign valid_o = valid_pipe[3];
      assign long_o  = result_s3;

      always @(posedge clock) begin
         if (reset) begin
            valid_pipe <= 4'b0000;
            sign_s0 <= 1'b0;
            exp_unbiased_s0 <= 12'd0;
            is_zero_denormal_s0 <= 1'b0;
            is_nan_s0 <= 1'b0;
            is_inf_s0 <= 1'b0;
            mantissa_s0 <= 53'd0;
            sign_s1 <= 1'b0;
            is_overflow_s1 <= 1'b0;
            is_underflow_s1 <= 1'b0;
            shift_s1 <= 6'd0;
            is_zero_denormal_s1 <= 1'b0;
            mantissa_s1 <= 64'd0;
            sign_s2 <= 1'b0;
            is_overflow_s2 <= 1'b0;
            is_underflow_s2 <= 1'b0;
            is_zero_denormal_s2 <= 1'b0;
            shifted_s2 <= 64'd0;
            result_s3 <= 64'd0;
         end else if (ready_i || !valid_o) begin
            valid_pipe <= {valid_pipe[2:0], valid_i};

            // Stage 0: Unpack
            sign_s0 <= double_i[63];
            exp_unbiased_s0 <= (double_i[62:52]) - 11'sd1023;
            is_zero_denormal_s0 <= ~|double_i[62:52];
            is_nan_s0 <= (&double_i[62:52]) && (|double_i[51:0]);
            is_inf_s0 <= (&double_i[62:52]) && (~|double_i[51:0]);
            mantissa_s0 <= {1'b1, double_i[51:0]};

            // Stage 0 -> 1
            sign_s1 <= sign_s0;
            is_overflow_s1 <= ($signed(exp_unbiased_s0) > 12'sd63);
            is_underflow_s1 <= ($signed(exp_unbiased_s0) < 12'sd0);
            is_zero_denormal_s1 <= is_zero_denormal_s0;
            shift_s1 <= ($signed(exp_unbiased_s0) < 12'sd0) ? 6'd63 :
                        ($signed(exp_unbiased_s0) > 12'sd63) ? 6'd0 :
                        (6'd63 - exp_unbiased_s0[5:0]);
            mantissa_s1 <= {mantissa_s0, 11'd0};

            // Stage 1 -> 2
            sign_s2 <= sign_s1;
            is_overflow_s2 <= is_overflow_s1;
            is_underflow_s2 <= is_underflow_s1;
            is_zero_denormal_s2 <= is_zero_denormal_s1;
            shifted_s2 <= mantissa_s1 >> shift_s1;

            // Stage 2 -> 3
            result_s3 <= (is_zero_denormal_s2 || is_nan_s0 || is_inf_s0 || is_overflow_s2 || is_underflow_s2) ?
                        (is_overflow_s2 ? 64'h8000000000000000 : 64'd0) :
                        (sign_s2 ? (~shifted_s2 + 1'b1) : shifted_s2);
         end
      end
   end

   //*****************************************************************************
   // STATE MACHINE MODE: Variable latency, minimal resources
   // Uses iterative shifting instead of barrel shifter
   // Based on fpu-master implementation
   //*****************************************************************************
   else begin : gen_fsm
      // State machine states
      localparam IDLE         = 3'd0,
                 UNPACK       = 3'd1,
                 SPECIAL_CASE = 3'd2,
                 CONVERT      = 3'd3,
                 PUT_RESULT   = 3'd4;

      reg [2:0]   state;
      reg [63:0]  input_reg;

      // Unpacked fields
      reg [63:0]  mantissa;
      reg signed [12:0] exp_unbiased;
      reg         sign;

      // Result
      reg [63:0]  result;
      reg         result_valid;

      // Output Assignment
      assign ready_o = (state == IDLE) ? 1'b1 : 1'b0;
      assign valid_o = result_valid;
      assign long_o  = result;

      // Sequential logic
      always @(posedge clock) begin
         if (reset) begin
            state <= IDLE;
            input_reg <= 64'd0;
            result_valid <= 1'b0;
            result <= 64'd0;
            mantissa <= 64'd0;
            exp_unbiased <= 13'sd0;
            sign <= 1'b0;
         end else begin
            // Clear result valid when acknowledged
            if (result_valid && ready_i) begin
               result_valid <= 1'b0;
            end

            // State machine
            case (state)
               IDLE: begin
                  if (ready_o && valid_i) begin
                     input_reg <= double_i;
                     state <= UNPACK;
                  end
               end

               UNPACK: begin
                  // Unpack: mantissa = {1, fraction, 11'b0}
                  mantissa <= {1'b1, input_reg[51:0], 11'd0};
                  exp_unbiased <= $signed({1'b0, input_reg[62:52]}) - 13'sd1023;
                  sign <= input_reg[63];
                  state <= SPECIAL_CASE;
               end

               SPECIAL_CASE: begin
                  // Handle special cases
                  if (exp_unbiased < 0) begin
                     // Underflow: result = 0
                     result <= 64'd0;
                     state <= PUT_RESULT;
                  end else if (exp_unbiased > 63) begin
                     // Overflow: result = 0x8000000000000000
                     result <= 64'h8000000000000000;
                     state <= PUT_RESULT;
                  end else begin
                     // Normal case: need to shift
                     state <= CONVERT;
                  end
               end

               CONVERT: begin
                  // Iterative conversion: shift right until exp_unbiased == 63
                  if (exp_unbiased < 63 && mantissa != 0) begin
                     exp_unbiased <= exp_unbiased + 1;
                     mantissa <= mantissa >> 1;
                  end else begin
                     // Conversion complete
                     if (mantissa[63]) begin
                        // Overflow after shift
                        result <= 64'h8000000000000000;
                     end else begin
                        // Apply sign
                        result <= sign ? (~mantissa + 1'b1) : mantissa;
                     end
                     state <= PUT_RESULT;
                  end
               end

               PUT_RESULT: begin
                  result_valid <= 1'b1;
                  if (result_valid && ready_i) begin
                     result_valid <= 1'b0;
                     state <= IDLE;
                  end
               end

               default: begin
                  state <= IDLE;
               end
            endcase
         end
      end
   end
endgenerate

endmodule
