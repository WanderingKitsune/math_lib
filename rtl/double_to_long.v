//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune
// SPDX-License-Identifier: MIT
// 
// File:        double_to_long.v
// Description: IEEE 754 Double-Precision to 64-bit Integer Converter
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/04  Port from Dawson's design, add AXI-Stream interface
//*****************************************************************************

module double_to_long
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
  output [63:0]                  long_o,     // 64-bit integer output
  output                         valid_o,   // Output valid
  input                          ready_i    // Downstream ready
);

//-----------------------------------------------------------------------------
// IEEE 754 Double Precision Format
//-----------------------------------------------------------------------------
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

//==========================================================================
// PIPELINE MODE
//==========================================================================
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
   reg  [11:0]   exp_unbiased_s1;
   reg           is_overflow_s1;
   reg  [5:0]    shift_s1;
   reg           is_zero_denormal_s1;
   reg  [63:0]   mantissa_s1;
   
   // Stage 2
   reg           sign_s2;
   reg           is_overflow_s2;
   reg           is_zero_denormal_s2;
   reg  [63:0]   shifted_s2;
   
   // Stage 3
   reg  [63:0]   result_s3;

   assign ready_o = ready_i;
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
         exp_unbiased_s1 <= 12'd0;
         is_overflow_s1 <= 1'b0;
         shift_s1 <= 6'd0;
         is_zero_denormal_s1 <= 1'b0;
         mantissa_s1 <= 64'd0;
         sign_s2 <= 1'b0;
         is_overflow_s2 <= 1'b0;
         is_zero_denormal_s2 <= 1'b0;
         shifted_s2 <= 64'd0;
         result_s3 <= 64'd0;
      end else if (ready_i) begin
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
         exp_unbiased_s1 <= exp_unbiased_s0;
         is_overflow_s1 <= ((exp_unbiased_s0) > 11'sd63);
         is_zero_denormal_s1 <= is_zero_denormal_s0;
         shift_s1 <= ((exp_unbiased_s0) < 11'sd0) ? 6'd63 :
                     ((exp_unbiased_s0) > 11'sd63) ? 6'd0 :
                     (6'd63 - exp_unbiased_s0[5:0]);
         mantissa_s1 <= {mantissa_s0, 11'd0};

         // Stage 1 -> 2
         sign_s2 <= sign_s1;
         is_overflow_s2 <= is_overflow_s1;
         is_zero_denormal_s2 <= is_zero_denormal_s1;
         shifted_s2 <= mantissa_s1 >> shift_s1;

         // Stage 2 -> 3
         result_s3 <= (is_zero_denormal_s2 || is_nan_s0 || is_inf_s0 || is_overflow_s2) ?
                      (is_overflow_s2 ? 64'h8000000000000000 : 64'd0) :
                      (sign_s2 ? (~shifted_s2 + 1'b1) : shifted_s2);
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
   wire [11:0]  exponent_i;
   wire [51:0]  fraction_i;
   wire signed [11:0] exp_unbiased;

   assign sign_i     = input_data[63];
   assign exponent_i  = input_data[62:52];
   assign fraction_i = input_data[51:0];
   assign exp_unbiased = (exponent_i) - 11'sd1023;

   assign ready_o = !input_valid;
   assign valid_o = valid_pipe[3];
   assign long_o  = result_reg;

   /* verilator lint_off UNUSEDSIGNAL */
   wire unused_ready = ready_i;
   /* verilator lint_on UNUSEDSIGNAL */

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
            input_data  <= double_i;
         end else if (!valid_pipe[0]) begin
            input_valid <= 1'b0;
         end

          if (valid_pipe[0]) begin
             reg [63:0] mantissa_full;
             reg [5:0]  shift_reg;
             reg [63:0] shifted_reg;
             /* verilator lint_off UNUSEDSIGNAL */
             reg        is_zero_denormal;
             /* verilator lint_on UNUSEDSIGNAL */
             reg        is_nan;
            reg        is_inf;
            reg        is_overflow;

            is_zero_denormal = ~|exponent_i;
            is_nan = (&exponent_i) && (|fraction_i);
            is_inf = (&exponent_i) && (~|fraction_i);
            is_overflow = ((exp_unbiased) > 11'sd63);

            mantissa_full = {1'b1, fraction_i, 11'd0};

            if ((exp_unbiased) < 0) begin
               result_pipeline <= 64'd0;
            end else if (is_overflow || is_nan || is_inf) begin
               result_pipeline <= is_overflow ? 64'h8000000000000000 : 64'd0;
            end else begin
               shift_reg = 6'd63 - exp_unbiased[5:0];
               shifted_reg = mantissa_full >> shift_reg;
               result_pipeline <= sign_i ? (~shifted_reg + 1'b1) : shifted_reg;
            end
         end
      end
   end
end

endmodule
