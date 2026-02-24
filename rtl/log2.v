//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:         log2.v
// Description:  Integer Logarithm Base 2 (equivalent to $clog2)
//               Returns the number of bits needed to represent the input value
//               clog2(0) = 0, clog2(1) = 0, clog2(2) = 1, clog2(3) = 2, etc.
//               Combinational logic with 0 latency
// Repository:  https://github.com/WanderingKitsune/math_lib
//
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/02/23  Initial release
//*****************************************************************************

module log2 #(
   parameter DATA_WIDTH = 32
) (
   input  [DATA_WIDTH-1:0]   data_i,
   output [$clog2(DATA_WIDTH)-1:0]  log2_o
);

integer i;
reg [DATA_WIDTH-1:0] log2_reg;
reg found;

assign log2_o = log2_reg[$clog2(DATA_WIDTH)-1:0];

always @(*) begin
    log2_reg = '0;
    found = 1'b0;
    for (i=DATA_WIDTH-1; i>=0; i=i-1) begin
        if (!found && data_i[i]) begin
            log2_reg = i;
            found = 1'b1;
        end
    end
end

endmodule
