//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune
// SPDX-License-Identifier: MIT
// 
// File:        double_to_float.v
// Description: IEEE 754 Double-Precision to Single-Precision Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Port from Dawson's design, add AXI-Stream interface
//*****************************************************************************

module double_to_float
#(
   parameter PIPELINE            = 0   // 0=Fixed-delay, 1=Pipeline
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
  output [31:0]                  float_o,    // IEEE 754 float output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//-----------------------------------------------------------------------------
// IEEE 754 Double to Single Precision Conversion
//-----------------------------------------------------------------------------
// Double:  sign(1) + exponent(11) + fraction(52)
// Float:   sign(1) + exponent(8)  + fraction(23)
//
// Conversion steps:
//   1. Copy sign bit
//   2. Convert exponent: exp_double - 1023 + 127
//   3. Round mantissa: 52 bits -> 23 bits with rounding

//==========================================================================
// PIPELINE MODE
//==========================================================================
if (PIPELINE) begin : gen_pipeline
   reg  [3:0]    valid_pipe;
   
   // Stage 0
   reg           sign_s0;
   reg  [10:0]   exp_double_s0;
   reg  [51:0]   fraction_s0;
   reg           is_zero_s0;
   reg           is_inf_nan_s0;
   
   // Stage 1
   reg           sign_s1;
   reg  [7:0]    exp_float_s1;
   reg  [22:0]   mantissa_s1;
   reg           guard_s1;
   reg           round_s1;
   reg           sticky_s1;
   
   // Stage 2
   reg           sign_s2;
   reg  [7:0]    exp_float_s2;
   reg  [22:0]   mantissa_s2;
   
   // Stage 3
   reg  [31:0]   result_s3;

   assign ready_o = ready_i;
   assign valid_o = valid_pipe[3];
   assign float_o = result_s3;

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe <= 4'b0000;
         sign_s0 <= 1'b0;
         exp_double_s0 <= 11'd0;
         fraction_s0 <= 52'd0;
         is_zero_s0 <= 1'b0;
         is_inf_nan_s0 <= 1'b0;
         sign_s1 <= 1'b0;
         exp_float_s1 <= 8'd0;
         mantissa_s1 <= 23'd0;
         guard_s1 <= 1'b0;
         round_s1 <= 1'b0;
         sticky_s1 <= 1'b0;
         sign_s2 <= 1'b0;
         exp_float_s2 <= 8'd0;
         mantissa_s2 <= 23'd0;
         result_s3 <= 32'd0;
      end else if (ready_i) begin
         valid_pipe <= {valid_pipe[2:0], valid_i};

         // Stage 0: Unpack
         sign_s0 <= double_i[63];
         exp_double_s0 <= double_i[62:52];
         fraction_s0 <= double_i[51:0];
         is_zero_s0 <= ~|exp_double_s0;
         is_inf_nan_s0 <= &exp_double_s0;

         // Stage 0 -> 1: Convert
         sign_s1 <= sign_s0;
         if (is_zero_s0) begin
            exp_float_s1 <= 8'd0;
            mantissa_s1 <= 23'd0;
            guard_s1 <= 1'b0;
            round_s1 <= 1'b0;
            sticky_s1 <= 1'b0;
         end else if (is_inf_nan_s0) begin
            exp_float_s1 <= 8'd255;
            mantissa_s1 <= |fraction_s0 ? 23'd1 : 23'd0;
            guard_s1 <= 1'b0;
            round_s1 <= 1'b0;
            sticky_s1 <= 1'b0;
         end else if (exp_double_s0 < 11'd897) begin
            exp_float_s1 <= 8'd0;
            mantissa_s1 <= {1'b1, fraction_s0[51:30]};
            guard_s1 <= fraction_s0[29];
            round_s1 <= fraction_s0[28];
            sticky_s1 <= |fraction_s0[27:0];
         end else if (exp_double_s0 > 11'd1150) begin
            exp_float_s1 <= 8'd255;
            mantissa_s1 <= 23'd0;
            guard_s1 <= 1'b0;
            round_s1 <= 1'b0;
            sticky_s1 <= 1'b0;
         end else begin
            exp_float_s1 <= exp_double_s0[9:2] - 11'd876 + 8'd127;
            mantissa_s1 <= fraction_s0[51:29];
            guard_s1 <= fraction_s0[28];
            round_s1 <= fraction_s0[27];
            sticky_s1 <= |fraction_s0[26:0];
         end

         // Stage 1 -> 2
         sign_s2 <= sign_s1;
         exp_float_s2 <= exp_float_s1;
         mantissa_s2 <= mantissa_s1;

         // Stage 2 -> 3: Pack
         result_s3 <= {sign_s2, exp_float_s2, mantissa_s2};
      end
   end
end

//==========================================================================
// FIXED-DELAY MODE
//==========================================================================
else begin : gen_fixed_delay
   reg  [3:0]    valid_pipe;
   reg           input_valid;
   reg  [63:0]   input_data;
   reg  [31:0]   result_pipeline;
   reg  [31:0]   result_reg;

   wire          sign_i;
   wire [10:0]  exp_double_i;
   wire [51:0]  fraction_i;

   assign sign_i      = input_data[63];
   assign exp_double_i = input_data[62:52];
   assign fraction_i  = input_data[51:0];

   assign ready_o = !input_valid;
   assign valid_o = valid_pipe[3];
   assign float_o = result_reg;

   /* verilator lint_off UNUSEDSIGNAL */
   wire unused_ready = ready_i;
   /* verilator lint_on UNUSEDSIGNAL */

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe      <= 4'b0000;
         input_valid     <= 1'b0;
         input_data      <= 64'd0;
         result_pipeline <= 32'd0;
         result_reg      <= 32'd0;
      end else begin
         valid_pipe <= {valid_pipe[2:0], input_valid};
         result_reg <= result_pipeline;

         if (ready_o && valid_i) begin
            input_valid <= 1'b1;
            input_data  <= double_i;
         end else if (!valid_pipe[0]) begin
            input_valid <= 1'b0;
         end

         if (valid_pipe[0]) begin
            reg [7:0]    exp_float;
            reg [22:0]   mantissa;
            reg          is_zero;
            reg          is_inf_nan;

            is_zero = ~|exp_double_i;
            is_inf_nan = &exp_double_i;

            if (is_zero) begin
               exp_float = 8'd0;
               mantissa = 23'd0;
            end else if (is_inf_nan) begin
               exp_float = 8'd255;
               mantissa = |fraction_i ? 23'd1 : 23'd0;
            end else if (exp_double_i < 11'd897) begin
               exp_float = 8'd0;
               mantissa = {1'b1, fraction_i[51:30]};
            end else if (exp_double_i > 11'd1150) begin
               exp_float = 8'd255;
               mantissa = 23'd0;
            end else begin
               exp_float = exp_double_i[9:2] - 11'd876 + 8'd127;
               mantissa = fraction_i[51:29];
            end

            result_pipeline <= {sign_i, exp_float, mantissa};
         end
      end
   end
end

endmodule
