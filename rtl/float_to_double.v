//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune
// SPDX-License-Identifier: MIT
// 
// File:        float_to_double.v
// Description: IEEE 754 Single-Precision to Double-Precision Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Port from Dawson's design, add AXI-Stream interface
//*****************************************************************************

module float_to_double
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
  output [63:0]                  double_o,   // IEEE 754 double output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//-----------------------------------------------------------------------------
// IEEE 754 Single to Double Precision Conversion
//-----------------------------------------------------------------------------
// Float:   sign(1) + exponent(8)  + fraction(23)
// Double:  sign(1) + exponent(11) + fraction(52)
//
// Conversion steps:
//   1. Copy sign bit
//   2. Convert exponent: exp_float - 127 + 1023
//   3. Extend mantissa: 23 bits -> 52 bits (add 29 zero bits)

//==========================================================================
// PIPELINE MODE
//==========================================================================
if (PIPELINE) begin : gen_pipeline
   reg  [3:0]    valid_pipe;
   
   // Stage 0
   reg           sign_s0;
   reg  [7:0]    exp_float_s0;
   reg  [22:0]   fraction_s0;
   reg           is_zero_s0;
   reg           is_inf_nan_s0;
   
   // Stage 1
   reg           sign_s1;
   reg  [10:0]   exp_double_s1;
   reg  [51:0]   fraction_s1;
   
   // Stage 2
   reg           sign_s2;
   reg  [10:0]   exp_double_s2;
   reg  [51:0]   fraction_s2;
   
   // Stage 3
   reg  [63:0]   result_s3;

   assign ready_o = ready_i;
   assign valid_o = valid_pipe[3];
   assign double_o = result_s3;

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe <= 4'b0000;
         sign_s0 <= 1'b0;
         exp_float_s0 <= 8'd0;
         fraction_s0 <= 23'd0;
         is_zero_s0 <= 1'b0;
         is_inf_nan_s0 <= 1'b0;
         sign_s1 <= 1'b0;
         exp_double_s1 <= 11'd0;
         fraction_s1 <= 52'd0;
         sign_s2 <= 1'b0;
         exp_double_s2 <= 11'd0;
         fraction_s2 <= 52'd0;
         result_s3 <= 64'd0;
      end else if (ready_i) begin
         valid_pipe <= {valid_pipe[2:0], valid_i};

         // Stage 0: Unpack
         sign_s0 <= float_i[31];
         exp_float_s0 <= float_i[30:23];
         fraction_s0 <= float_i[22:0];
         is_zero_s0 <= ~|exp_float_s0;
         is_inf_nan_s0 <= &exp_float_s0;

         // Stage 0 -> 1: Convert
         sign_s1 <= sign_s0;
         if (is_zero_s0) begin
            exp_double_s1 <= 11'd0;
            fraction_s1 <= 52'd0;
         end else if (is_inf_nan_s0) begin
            exp_double_s1 <= 11'd2047;
            fraction_s1 <= 52'd0;
         end else if (exp_float_s0 == 8'd0) begin
            exp_double_s1 <= 11'd0;
            fraction_s1 <= {fraction_s0, 29'd0};
         end else begin
            exp_double_s1 <= ({1'b0, exp_float_s0}) - 8'sd127 + 11'sd1023;
            fraction_s1 <= {fraction_s0, 29'd0};
         end

         // Stage 1 -> 2
         sign_s2 <= sign_s1;
         exp_double_s2 <= exp_double_s1;
         fraction_s2 <= fraction_s1;

         // Stage 2 -> 3: Pack
         result_s3 <= {sign_s2, exp_double_s2, fraction_s2};
      end
   end
end

//==========================================================================
// FIXED-DELAY MODE
//==========================================================================
else begin : gen_fixed_delay
   reg  [3:0]    valid_pipe;
   reg           input_valid;
   reg  [31:0]   input_data;
   reg  [63:0]   result_pipeline;
   reg  [63:0]   result_reg;

   wire          sign_i;
   wire [7:0]   exp_float_i;
   wire [22:0]  fraction_i;

   assign sign_i      = input_data[31];
   assign exp_float_i = input_data[30:23];
   assign fraction_i  = input_data[22:0];

   assign ready_o = !input_valid;
   assign valid_o = valid_pipe[3];
   assign double_o = result_reg;

   /* verilator lint_off UNUSEDSIGNAL */
   wire unused_ready = ready_i;
   /* verilator lint_on UNUSEDSIGNAL */

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe      <= 4'b0000;
         input_valid     <= 1'b0;
         input_data      <= 32'd0;
         result_pipeline <= 64'd0;
         result_reg      <= 64'd0;
      end else begin
         valid_pipe <= {valid_pipe[2:0], input_valid};
         result_reg <= result_pipeline;

         if (ready_o && valid_i) begin
            input_valid <= 1'b1;
            input_data  <= float_i;
         end else if (!valid_pipe[0]) begin
            input_valid <= 1'b0;
         end

         if (valid_pipe[0]) begin
            reg [10:0]  exp_double;
            reg [51:0]  fraction;
            reg         is_zero;
            reg         is_inf_nan;

            is_zero = ~|exp_float_i;
            is_inf_nan = &exp_float_i;

            if (is_zero) begin
               exp_double = 11'd0;
               fraction = 52'd0;
            end else if (is_inf_nan) begin
               exp_double = 11'd2047;
               fraction = 52'd0;
            end else if (exp_float_i == 8'd0) begin
               exp_double = 11'd0;
               fraction = {fraction_i, 29'd0};
            end else begin
               exp_double = ({1'b0, exp_float_i}) - 8'sd127 + 11'sd1023;
               fraction = {fraction_i, 29'd0};
            end

            result_pipeline <= {sign_i, exp_double, fraction};
         end
      end
   end
end

endmodule
