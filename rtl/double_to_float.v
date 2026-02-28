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
module double_to_float (
   input  [63:0] double_i,
   output [31:0] float_o
);

//*****************************************************************************
// Internal signals
//*****************************************************************************
wire        sign;
wire [10:0] exp_double;
wire [51:0] fraction;
wire        is_zero;
wire        is_inf;
wire        is_nan;
wire        is_special;
wire signed [10:0] exp_scaled;
wire        exp_overflow;
wire        exp_underflow;
wire        exp_clamp;
wire [7:0]  exp_result;
wire [22:0] mantissa;
wire [22:0] mantissa_result;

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
assign sign       = double_i[63];
assign exp_double = double_i[62:52];
assign fraction   = double_i[51:0];

// Special case detection
assign is_zero    = ~|exp_double & ~|fraction;
assign is_inf     = &exp_double & ~|fraction;
assign is_nan     = &exp_double & |fraction;
assign is_special = is_zero | is_inf | is_nan;

// Exponent conversion and range check
assign exp_scaled    = signed'(exp_double) - 11'sd1023 + 11'sd127;
assign exp_overflow  = (exp_scaled > 11'sd255);
assign exp_underflow = (exp_scaled < 11'sd0);
assign exp_clamp     = exp_overflow | exp_underflow;

// Exponent output
assign exp_result = is_special ? (is_zero ? 8'd0 : 8'd255) :
                    exp_clamp    ? 8'd0 :
                    exp_scaled[7:0];

// Mantissa output
assign mantissa = fraction[51:29];
assign mantissa_result = is_special ? (is_zero ? 23'd0 :
                                      is_nan ? (mantissa == 23'd0 ? 23'd1 : mantissa) :
                                      23'd0) :
                        exp_clamp ? 23'd0 :
                        mantissa;

// Output
assign float_o = {sign, exp_result, mantissa_result};

endmodule
