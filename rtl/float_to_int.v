//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MI//
// File:        float_to_int.v
// Description: IEEE 754 Floating-Point to Integer Converter
//              PIPELINE=1: 3-cycle pipeline with full handshaking
//              PIPELINE=0: State machine, variable latency, minimal resources
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Initial release with barrel shifter and pipeline
//*****************************************************************************

module float_to_int
#(
   parameter PIPELINE            = 0   // 0=State machine, 1=Pipeline
)
(
  // Clock & Reset
  input                          clock,
  input                          reset,

  // AXI-Stream-like Handshake
  // Inputs
  input  [31:0]                  float_i,   // IEEE 754 float input
  input                          valid_i,   // Input valid
  output                         ready_o,   // Ready for input

  // Outputs
  output [31:0]                  int_o,     // Integer output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//*****************************************************************************
// IEEE 754 Single Precision Format
//*****************************************************************************
//
// 31     23        22            0
// +------+---------+-------------+
// | 1bit |  8bit   |    23bit    |
// +------+---------+-------------+
//  sign   exponent    fraction
//
// Value Calculation:
//   Normalized:  (-1)^sign * 2^(exponent-127) * (1.fraction)
//   Denormalized: (-1)^sign * 2^(-126) * (0.fraction)
//
// Conversion to Integer:
//   exp_unbiased < 0:   result = 0 (underflow)
//   exp_unbiased > 31:  result = 0x80000000 (overflow)
//   Otherwise: shift mantissa right by (31 - exp_unbiased) bits
//
generate
   // PIPELINE MODE: 3-cycle latency with full handshaking
   // Uses barrel shifter for single-cycle conversion
   if (PIPELINE) begin : gen_pipeline
      wire          sign_i;
      wire [7:0]    exponent_i;
      wire [22:0]   fraction_i;
      reg  [3:0]    valid_pipe;

      // Stage 0: Input Capture
      reg  [22:0]   fraction_s0;
      reg           sign_s0;
      reg  [7:0]    exp_unbiased_s0;
      reg           is_zero_denormal_s0;

      // Stage 1: Shift Computation
      reg           sign_s1;
      reg  [31:0]   mantissa_s1;
      reg           is_overflow_s1;
      reg           is_underflow_s1;
      reg  [5:0]    shift_s1;
      reg           is_zero_denormal_s1;

      // Stage 2: Barrel Shift
      reg           sign_s2;
      reg           is_overflow_s2;
      reg           is_underflow_s2;
      reg           is_zero_denormal_s2;
      reg  [31:0]   shifted_s2;

      // Stage 3: Output Result
      reg  [31:0]   result_s3;

      // Input Unpacking
      assign sign_i = float_i[31];
      assign exponent_i = float_i[30:23];
      assign fraction_i = float_i[22:0];

      // Output Assignment
      assign ready_o = ready_i || !valid_o;
      assign valid_o = valid_pipe[3];
      assign int_o   = result_s3;

      always @(posedge clock) begin
         if (reset) begin
            valid_pipe <= 4'b0000;
            fraction_s0 <= 23'd0;
            sign_s0 <= 1'b0;
            exp_unbiased_s0 <= 8'd0;
            is_zero_denormal_s0 <= 1'b0;
            sign_s1 <= 1'b0;
            mantissa_s1 <= 32'd0;
            is_overflow_s1 <= 1'b0;
            shift_s1 <= 6'd0;
            is_zero_denormal_s1 <= 1'b0;
            sign_s2 <= 1'b0;
            is_overflow_s2 <= 1'b0;
            is_zero_denormal_s2 <= 1'b0;
            shifted_s2 <= 32'd0;
            result_s3 <= 32'd0;
         end else if (ready_i || !valid_o) begin
            // Pipeline valid shift
            valid_pipe <= {valid_pipe[2:0], valid_i};

            // Stage 0: Unpack floating-point
            fraction_s0 <= fraction_i;
            sign_s0 <= sign_i;
            exp_unbiased_s0 <= exponent_i - 8'd127;
            is_zero_denormal_s0 <= ~|exponent_i;

            // Stage 0 -> 1: Compute shift amount
            sign_s1 <= sign_s0;
            mantissa_s1 <= {1'b1, fraction_s0, 8'd0};
            is_overflow_s1 <= ($signed(exp_unbiased_s0) > 8'sd31);
            is_underflow_s1 <= ($signed(exp_unbiased_s0) < 8'sd0);
            shift_s1 <= ($signed(exp_unbiased_s0) < 8'sd0) ? 6'd31 :
                        (($signed(exp_unbiased_s0) > 8'sd31) ? 6'd0 :
                        (6'd31 - exp_unbiased_s0[4:0]));
            is_zero_denormal_s1 <= is_zero_denormal_s0;

            // Stage 1 -> 2: Barrel shift mantissa
            sign_s2 <= sign_s1;
            is_overflow_s2 <= is_overflow_s1;
            is_underflow_s2 <= is_underflow_s1;
            is_zero_denormal_s2 <= is_zero_denormal_s1;
            shifted_s2 <= mantissa_s1 >> shift_s1;

            // Stage 2 -> 3: Handle special cases and sign conversion
            result_s3 <= (is_zero_denormal_s2 || is_overflow_s2 ||
                        shifted_s2[31] || is_underflow_s2) ?
                        (is_overflow_s2 ? 32'h80000000 : 32'd0) :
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
      reg [31:0]  input_reg;

      // Unpacked fields
      reg [31:0]  mantissa;
      reg signed [8:0] exp_unbiased;
      reg         sign;

      // Result
      reg [31:0]  result;
      reg         result_valid;

      // Output Assignment
      assign ready_o = (state == IDLE)? 1'b1 : 1'b0;
      assign valid_o = result_valid;
      assign int_o   = result;

      // Sequential logic
      always @(posedge clock) begin
         if (reset) begin
            state <= IDLE;
            input_reg <= 32'd0;
            result_valid <= 1'b0;
            result <= 32'd0;
            mantissa <= 32'd0;
            exp_unbiased <= 9'sd0;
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
                     input_reg <= float_i;
                     state <= UNPACK;
                  end
               end

               UNPACK: begin
                  // Unpack: mantissa = {1, fraction, 8'b0}
                  mantissa <= {1'b1, input_reg[22:0], 8'd0};
                  exp_unbiased <= $signed({1'b0, input_reg[30:23]}) - 9'sd127;
                  sign <= input_reg[31];
                  state <= SPECIAL_CASE;
               end

               SPECIAL_CASE: begin
                  // Handle special cases
                  if (exp_unbiased < 0) begin
                     // Underflow: result = 0
                     result <= 32'd0;
                     state <= PUT_RESULT;
                  end else if (exp_unbiased > 31) begin
                     // Overflow: result = 0x80000000
                     result <= 32'h80000000;
                     state <= PUT_RESULT;
                  end else begin
                     // Normal case: need to shift
                     state <= CONVERT;
                  end
               end

               CONVERT: begin
                  // Iterative conversion: shift right until exp_unbiased == 31
                  if (exp_unbiased < 31 && mantissa != 0) begin
                     exp_unbiased <= exp_unbiased + 1;
                     mantissa <= mantissa >> 1;
                  end else begin
                     // Conversion complete
                     if (mantissa[31]) begin
                        // Overflow after shift
                        result <= 32'h80000000;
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
