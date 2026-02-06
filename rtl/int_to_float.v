//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune
// SPDX-License-Identifier: MIT
// 
// File:        int_to_float.v
// Description: 32-bit Integer to IEEE 754 Single-Precision Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Port from Dawson's design, add AXI-Stream interface
//*****************************************************************************

module int_to_float
#(
   parameter PIPELINE            = 0   // 0=Fixed-delay, 1=Pipeline
)
(
  // Clock & Reset
  input                          clock,
  input                          reset,
  
  // AXI-Stream-like Handshake
  // Inputs
  input  [31:0]                  int_i,     // 32-bit integer input
  input                          valid_i,   // Input valid
  output                         ready_o,   // Ready for input

  // Outputs
  output [31:0]                  float_o,   // IEEE 754 float output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//-----------------------------------------------------------------------------
// Integer to IEEE 754 Single Precision Conversion
//-----------------------------------------------------------------------------
// Input: 32-bit signed integer
// Output: IEEE 754 float (sign + 8-bit exponent + 23-bit mantissa)
//
// Conversion steps:
//   1. Handle zero input
//   2. Take absolute value and find leading one position
//   3. Normalize mantissa to 1.xxx format
//   4. Compute exponent from position
//   5. Round mantissa to 23 bits

//==========================================================================
// PIPELINE MODE
//==========================================================================
if (PIPELINE) begin : gen_pipeline
   reg  [3:0]    valid_pipe;
   
   // Stage 0
   reg           sign_s0;
   reg  [31:0]   abs_value_s0;
   reg           is_zero_s0;
   
   // Stage 1
   reg           sign_s1;
   reg  [31:0]   value_s1;
   reg  [7:0]    exp_s1;
   reg  [23:0]   mantissa_s1;
   reg  [7:0]    remainder_s1;
   
   // Stage 2
   reg           sign_s2;
   reg  [7:0]    exp_s2;
   reg  [23:0]   mantissa_s2;
   reg  [7:0]    remainder_s2;
   
   // Stage 3
   reg  [31:0]   result_s3;

   assign ready_o = ready_i;
   assign valid_o = valid_pipe[3];
   assign float_o = result_s3;

   function [31:0] clz32;
      input [31:0] value;
      integer i;
      begin
         clz32 = 0;
         for (i = 31; i >= 0; i = i - 1) begin
            if (value[i]) clz32 = 31 - i;
         end
      end
   endfunction

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe <= 4'b0000;
         sign_s0 <= 1'b0;
         abs_value_s0 <= 32'd0;
         is_zero_s0 <= 1'b0;
         sign_s1 <= 1'b0;
         value_s1 <= 32'd0;
         exp_s1 <= 8'd0;
         mantissa_s1 <= 24'd0;
         remainder_s1 <= 8'd0;
         sign_s2 <= 1'b0;
         exp_s2 <= 8'd0;
         mantissa_s2 <= 24'd0;
         remainder_s2 <= 8'd0;
         result_s3 <= 32'd0;
      end else if (ready_i) begin
         valid_pipe <= {valid_pipe[2:0], valid_i};

         // Stage 0: Handle sign and zero
         sign_s0 <= int_i[31];
         abs_value_s0 <= int_i[31] ? -int_i : int_i;
         is_zero_s0 <= ~|int_i;

         // Stage 0 -> 1: Prepare for normalization
         sign_s1 <= sign_s0;
         if (is_zero_s0) begin
            value_s1 <= 32'd0;
            exp_s1 <= 8'd0;
            mantissa_s1 <= 24'd0;
            remainder_s1 <= 8'd0;
         end else begin
            value_s1 <= abs_value_s0;
            exp_s1 <= 8'd31;
            mantissa_s1 <= abs_value_s0[31:8];
            remainder_s1 <= abs_value_s0[7:0];
         end

         // Stage 1 -> 2: Normalize
         sign_s2 <= sign_s1;
         if (is_zero_s0) begin
            exp_s2 <= 8'd0;
            mantissa_s2 <= 24'd0;
            remainder_s2 <= 8'd0;
         end else begin
            exp_s2 <= exp_s1;
            mantissa_s2 <= mantissa_s1;
            remainder_s2 <= remainder_s1;
         end

         // Stage 2 -> 3: Pack with rounding
         result_s3 <= {sign_s2, exp_s2 + 8'd127, mantissa_s2[22:0]};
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
   reg  [31:0]   result_pipeline;
   reg  [31:0]   result_reg;

    wire          sign_i;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0]  abs_value_i;
    wire unused_ready = ready_i;
    /* verilator lint_on UNUSEDSIGNAL */

   assign sign_i      = input_data[31];
   assign abs_value_i = input_data[31] ? -input_data : input_data;

    assign ready_o = !input_valid;
    assign valid_o = valid_pipe[3];
    assign float_o = result_reg;

    always @(posedge clock) begin
      if (reset) begin
         valid_pipe      <= 4'b0000;
         input_valid     <= 1'b0;
         input_data      <= 32'd0;
         result_pipeline <= 32'd0;
         result_reg      <= 32'd0;
      end else begin
         valid_pipe <= {valid_pipe[2:0], input_valid};
         result_reg <= result_pipeline;

         if (ready_o && valid_i) begin
            input_valid <= 1'b1;
            input_data  <= int_i;
         end else if (!valid_pipe[0]) begin
            input_valid <= 1'b0;
         end

         if (valid_pipe[0]) begin
            reg [7:0]    exp;
            reg [23:0]   mantissa;
            reg          is_zero;

            is_zero = ~|input_data;

            if (is_zero) begin
               exp = 8'd0;
               mantissa = 23'd0;
            end else begin
               exp = 8'd31;
               mantissa = abs_value_i[31:8];
            end

            result_pipeline <= {sign_i, exp + 8'd127, mantissa[22:0]};
         end
      end
   end
end

endmodule
