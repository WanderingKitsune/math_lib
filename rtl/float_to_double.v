//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:        float_to_double.v
// Description: IEEE 754 Single-Precision to Double-Precision Converter
//              Pure combinational logic, 0 latency
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/05  Initial release
//*****************************************************************************
module float_to_double (
   input  [31:0] float_i,
   output [63:0] double_o
);

//*****************************************************************************
// Internal signals
//*****************************************************************************
wire        sign;
wire [7:0]  exp_float;
wire [22:0] fraction;
wire        is_zero;
wire        is_inf;
wire        is_nan;
wire        is_denormal;
wire [10:0] exp_double;
wire [51:0] mantissa;

//*****************************************************************************
// IEEE 754 Format:
// Float:   sign(1) + exponent(8) + fraction(23)
// Double:  sign(1) + exponent(11) + fraction(52)
//
// Conversion:
//  1. Copy sign bit
//  2. Special cases: zero, infinity, NaN
//  3. Normal:     exponent = exp - 127 + 1023, mantissa = {fraction, 29'd0}
//  4. Denormal:   exponent = 0, mantissa = {fraction, 29'd0} (隐含0)
//*****************************************************************************
assign sign       = float_i[31];
assign exp_float  = float_i[30:23];
assign fraction   = float_i[22:0];

assign is_zero    = ~|exp_float && ~|fraction;
assign is_inf     = &exp_float && ~|fraction;
assign is_nan     = &exp_float && |fraction;
assign is_denormal = (exp_float == 8'd0) && |fraction;

assign exp_double = is_zero ? 11'd0 :
                    is_inf ? 11'd2047 :
                    is_denormal ? 11'd0 :
                    ({3'd0, exp_float} - 11'd127 + 11'd1023);

assign mantissa = is_zero ? 52'd0 :
                  is_inf ? 52'd0 :
                  is_nan ? {1'b1, fraction, 28'd0} :
                  {fraction, 29'd0};

assign double_o = {sign, exp_double, mantissa};

endmodule
