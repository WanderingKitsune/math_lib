//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune
// SPDX-License-Identifier: MIT
// 
// File:        long_to_double.v
// Description: 64-bit Integer to IEEE 754 Double-Precision Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Port from Dawson's design, add AXI-Stream interface
//*****************************************************************************

module long_to_double
#(
   parameter PIPELINE            = 0   // 0=Fixed-delay, 1=Pipeline
)
(
  // Clock & Reset
  input                          clock,
  input                          reset,
  
  // AXI-Stream-like Handshake
  // Inputs
  input  [63:0]                  long_i,    // 64-bit integer input
  input                          valid_i,   // Input valid
  output                         ready_o,   // Ready for input

  // Outputs
  output [63:0]                  double_o,   // IEEE 754 double output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//-----------------------------------------------------------------------------
// 64-bit Integer to IEEE 754 Double Precision Conversion
//-----------------------------------------------------------------------------
// Input: 64-bit signed integer
// Output: IEEE 754 double (sign + 11-bit exponent + 52-bit mantissa)
//
// Conversion steps:
//   1. Handle zero input
//   2. Take absolute value and find leading one position
//   3. Normalize mantissa to 1.xxx format
//   4. Compute exponent from position
//   5. Round mantissa to 52 bits

//==========================================================================
// PIPELINE MODE
//==========================================================================
if (PIPELINE) begin : gen_pipeline
   reg  [3:0]    valid_pipe;
   
   // Stage 0
   reg           sign_s0;
   reg  [63:0]   abs_value_s0;
   reg           is_zero_s0;
   
   // Stage 1
   reg           sign_s1;
   reg  [63:0]   value_s1;
   reg  [10:0]   exp_s1;
   reg  [52:0]   mantissa_s1;
   reg  [10:0]   remainder_s1;
   
   // Stage 2
   reg           sign_s2;
   reg  [10:0]   exp_s2;
   reg  [52:0]   mantissa_s2;
   reg  [10:0]   remainder_s2;
   
   // Stage 3
   reg  [63:0]   result_s3;

   assign ready_o = ready_i;
   assign valid_o = valid_pipe[3];
   assign double_o = result_s3;

   always @(posedge clock) begin
      if (reset) begin
         valid_pipe <= 4'b0000;
         sign_s0 <= 1'b0;
         abs_value_s0 <= 64'd0;
         is_zero_s0 <= 1'b0;
         sign_s1 <= 1'b0;
         value_s1 <= 64'd0;
         exp_s1 <= 11'd0;
         mantissa_s1 <= 53'd0;
         remainder_s1 <= 11'd0;
         sign_s2 <= 1'b0;
         exp_s2 <= 11'd0;
         mantissa_s2 <= 53'd0;
         remainder_s2 <= 11'd0;
         result_s3 <= 64'd0;
      end else if (ready_i) begin
         valid_pipe <= {valid_pipe[2:0], valid_i};

         // Stage 0: Handle sign and zero
         sign_s0 <= long_i[63];
         abs_value_s0 <= long_i[63] ? -long_i : long_i;
         is_zero_s0 <= ~|long_i;

         // Stage 0 -> 1: Prepare for normalization
         sign_s1 <= sign_s0;
         if (is_zero_s0) begin
            value_s1 <= 64'd0;
            exp_s1 <= 11'd0;
            mantissa_s1 <= 53'd0;
            remainder_s1 <= 11'd0;
         end else begin
            value_s1 <= abs_value_s0;
            exp_s1 <= 11'd63;
            mantissa_s1 <= abs_value_s0[63:11];
            remainder_s1 <= abs_value_s0[10:0];
         end

         // Stage 1 -> 2: Normalize
         sign_s2 <= sign_s1;
         if (is_zero_s0) begin
            exp_s2 <= 11'd0;
            mantissa_s2 <= 53'd0;
            remainder_s2 <= 11'd0;
         end else begin
            exp_s2 <= exp_s1;
            mantissa_s2 <= mantissa_s1;
            remainder_s2 <= remainder_s1;
         end

         // Stage 2 -> 3: Pack
         result_s3 <= {sign_s2, exp_s2 + 11'd1023, mantissa_s2[51:0]};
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
    reg  [63:0]   result_pipeline;
    reg  [63:0]   result_reg;

    wire          sign_i;
    wire [63:0]  abs_value_i;
    wire          is_zero;

    assign sign_i      = input_data[63];
    assign abs_value_i = input_data[63] ? -input_data : input_data;
    assign is_zero     = ~|input_data;

    assign ready_o = !input_valid;
    assign valid_o = valid_pipe[3];
    assign double_o = result_reg;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_ready = ready_i;
    /* verilator lint_on UNUSEDSIGNAL */

    function [10:0] clz64;
       input [63:0] value;
       integer i;
       begin
          clz64 = 64;
          for (i = 63; i >= 0; i = i - 1) begin
             if (value[i]) begin
                clz64 = 63 - i;
                i = 0;
             end
          end
       end
    endfunction

    always @(posedge clock) begin
       if (reset) begin
          valid_pipe      <= 4'b0000;
          input_valid     <= 1'b0;
          input_data      <= 64'd0;
          result_pipeline <= 64'd0;
          result_reg      <= 64'd0;
       end else begin
          valid_pipe <= {valid_pipe[2:0], input_valid};
          result_reg <= result_pipeline;

          if (ready_o && valid_i) begin
             input_valid <= 1'b1;
             input_data  <= long_i;
          end else if (!valid_pipe[0]) begin
             input_valid <= 1'b0;
          end

          if (valid_pipe[0]) begin
             reg [10:0]   exp;
             reg [51:0]   mantissa;
             reg [10:0]   pos;
             /* verilator lint_off UNUSEDSIGNAL */
             reg [63:0]   shifted;
             /* verilator lint_on UNUSEDSIGNAL */

             if (is_zero) begin
                exp = 11'd0;
                mantissa = 52'd0;
             end else begin
                pos = clz64(abs_value_i);
                exp = 11'd1023 + (11'd63 - pos);
                shifted = abs_value_i << pos;
                mantissa = shifted[63:12];
             end

             result_pipeline <= {sign_i, exp, mantissa};
          end
       end
    end
 end

endmodule
