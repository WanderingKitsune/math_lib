//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
// 
// File:        float_to_int.v
// Description: IEEE 754 Floating-Point to Integer Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Initial release with barrel shifter and pipeline
//*****************************************************************************

module float_to_int
#(
   parameter PIPELINE            = 0   // 0=Fixed-delay, 1=Pipeline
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

//-----------------------------------------------------------------------------
// IEEE 754 Single Precision Format
//-----------------------------------------------------------------------------
// +-------+-----------+-----------+
// | sign  | exponent  | fraction  |
// |   1   |     8     |    23     |
// +-------+-----------+-----------+
//  31       30-23        22-0
//
// Value Calculation:
//   Normalized:  (-1)^sign * 2^(exponent-127) * (1.fraction)
//   Denormalized: (-1)^sign * 2^(-126) * (0.fraction)
//
// Conversion to Integer:
//   exp_unbiased < 0:   result = 0 (underflow)
//   exp_unbiased > 31:  result = 0x80000000 (overflow)
//   Otherwise: shift mantissa right by (31 - exp_unbiased) bits

//-----------------------------------------------------------------------------
// PIPELINE MODE: 3-cycle latency with full handshaking
//-----------------------------------------------------------------------------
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
   assign sign_i     = float_i[31];
   assign exponent_i  = float_i[30:23];
   assign fraction_i = float_i[22:0];

   // Output Assignment
   assign ready_o = ready_i;
   assign valid_o = valid_pipe[3];
   assign int_o   = result_s3;

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe <= 4'b0000;
         fraction_s0 <= 23'd0;
         sign_s0     <= 1'b0;
         exp_unbiased_s0 <= 8'd0;
         is_zero_denormal_s0 <= 1'b0;
         sign_s1     <= 1'b0;
         mantissa_s1 <= 32'd0;
         is_overflow_s1 <= 1'b0;
         shift_s1    <= 6'd0;
         is_zero_denormal_s1 <= 1'b0;
         sign_s2     <= 1'b0;
         is_overflow_s2 <= 1'b0;
         is_zero_denormal_s2 <= 1'b0;
         shifted_s2  <= 32'd0;
         result_s3   <= 32'd0;
      end else if (ready_i) begin
         // Pipeline valid shift
         valid_pipe <= {valid_pipe[2:0], valid_i};

         // Stage 0: Unpack floating-point
         fraction_s0 <= fraction_i;
         sign_s0     <= sign_i;
         exp_unbiased_s0 <= exponent_i - 8'd127;
         is_zero_denormal_s0 <= ~|exponent_i;

         // Stage 0 -> 1: Compute shift amount
         sign_s1 <= sign_s0;
         mantissa_s1 <= {1'b1, fraction_s0, 8'd0};
         is_overflow_s1 <= ((exp_unbiased_s0) > 8'sd31);
         is_underflow_s1 <= ((exp_unbiased_s0) < 8'sd0);
         shift_s1 <= ((exp_unbiased_s0) < 8'sd0) ? 6'd31 :
                     ((exp_unbiased_s0) > 8'sd31) ? 6'd0 :
                     (6'd31 - exp_unbiased_s0[4:0]);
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

//-----------------------------------------------------------------------------
// FIXED-DELAY MODE: 4-cycle latency with backpressure support
//-----------------------------------------------------------------------------
else begin : gen_fixed_delay
   reg  [3:0]    valid_pipe;
   reg           input_valid;
   reg  [31:0]   input_data;
   reg  [31:0]   result_pipeline;
   reg  [31:0]   result_reg;

   wire          sign_i;
   wire [7:0]    exponent_i;
   wire [22:0]   fraction_i;
   wire signed [7:0] exp_unbiased;

   // Input Unpacking
   assign sign_i     = input_data[31];
   assign exponent_i  = input_data[30:23];
   assign fraction_i = input_data[22:0];
   assign exp_unbiased = (exponent_i) - 8'sd127;

   // Output Assignment
   assign ready_o = !input_valid;
   assign valid_o = valid_pipe[3];
   assign int_o   = result_reg;

   /* verilator lint_off UNUSEDSIGNAL */
   wire unused_ready = ready_i;
   /* verilator lint_on UNUSEDSIGNAL */

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe      <= 4'b0000;
         input_valid     <= 1'b0;
         input_data      <= 32'd0;
         result_pipeline <= 32'd0;
         result_reg      <= 32'd0;
      end else begin
         // Pipeline valid shift
         valid_pipe <= {valid_pipe[2:0], input_valid};
         result_reg <= result_pipeline;

         // Input Handshake: Accept new data when ready
         if (ready_o && valid_i) begin
            input_valid <= 1'b1;
            input_data  <= float_i;
         end else if (!valid_pipe[0]) begin
            input_valid <= 1'b0;
         end

         // Stage 1: Compute result
         if (valid_pipe[0]) begin
            if (exp_unbiased < 0) begin
               // Underflow: result = 0
               result_pipeline <= 32'd0;
            end else if (exp_unbiased > 31) begin
               // Overflow: result = 0x80000000
               result_pipeline <= 32'h80000000;
            end else begin
               // Normal conversion
               reg [31:0] mantissa_full;
               reg [5:0]  shift_reg;
               reg [31:0] shifted_reg;

               mantissa_full = {1'b1, fraction_i, 8'd0};
               shift_reg    = 6'd31 - exp_unbiased[4:0];
               shifted_reg  = mantissa_full >> shift_reg;

               if (shifted_reg[31]) begin
                  result_pipeline <= 32'd0;
               end else begin
                  result_pipeline <= sign_i ?
                                     (~shifted_reg + 1'b1) : shifted_reg;
               end
            end
         end
      end
   end
end

endmodule
