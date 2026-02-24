//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:        double_to_float.v
// Description: IEEE 754 Double-Precision to Single-Precision Converter
//              Pure combinational logic, 0 latency
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/05  Initial release
//*****************************************************************************
//
// IEEE 754 Format:
// Double:  sign(1) + exponent(11) + fraction(52)
// Float:   sign(1) + exponent(8) + fraction(23)
//
// Conversion:
//  1. Copy sign bit
//  2. Special cases: zero, infinity, NaN
//  3. Normal:
//     - exponent = exp_double - 1023 + 127
//     - mantissa = fraction >> 29
//  4. Handle overflow/underflow
//*****************************************************************************

module double_to_float (
   input  [63:0] double_i,
   output [31:0] float_o
);

   wire         sign;
   wire [10:0] exp_double;
   wire [51:0] fraction;
   wire        is_zero;
   wire        is_inf;
   wire        is_nan;
   wire        is_overflow;
   wire        is_underflow;

   assign sign       = double_i[63];
   assign exp_double = double_i[62:52];
   assign fraction   = double_i[51:0];

   assign is_zero    = ~|exp_double && ~|fraction;
   assign is_inf     = &exp_double && ~|fraction;
   assign is_nan     = &exp_double && |fraction;

   assign is_overflow  = (exp_double > 11'd1153);
   assign is_underflow = (exp_double < 11'd897);

   /* verilator lint_off UNUSEDSIGNAL */
   wire [10:0] exp_offset = (exp_double >= 11'd1023) ?
                            (exp_double - 11'd1023 + 11'd127) : 11'd0;
   /* verilator lint_on UNUSEDSIGNAL */

   wire [7:0] exp_result = is_zero ? 8'd0 :
                           is_inf ? 8'd255 :
                           is_overflow ? 8'd255 :
                           is_underflow ? 8'd0 :
                           is_nan ? 8'd255 :
                           exp_offset[7:0];

   wire [22:0] nan_mantissa = fraction[51:29];
   wire [22:0] mantissa_result = is_zero ? 23'd0 :
                                   is_inf ? 23'd0 :
                                   is_nan ? (nan_mantissa == 23'd0 ? 23'd1 : nan_mantissa) :
                                   is_overflow ? 23'd0 :
                                   is_underflow ? 23'd0 :
                                   fraction[51:29];

   assign float_o = {sign, exp_result, mantissa_result};

endmodule
