//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
// 
// File:        cordic.v
// Description: CORDIC Algorithm Implementation for Sine and Cosine
// Repository:  https://github.com/WanderingKitsune/math_lib
// 
// Modification History:
// Ver   Who       Date        Changes
// ----  ----  ----------  ----------------------------------------------------
// 1.0   wk    2026/01/29  Initial release
//*****************************************************************************

module cordic
#(
   parameter DATA_WIDTH          = 16,    // Width of x/y
   parameter ANGLE_WIDTH         = 32,    // Width of angle
   parameter ITERATIONS          = 16,    // CORDIC iterations
   parameter GUARD_BITS          = 4,     // Extra precision bits
   parameter PIPELINE            = 0      // 1=Enabled, 0=Disabled
)
(
  // Clock & Reset
  input                          clock,
  input                          reset,
  
  // AXI-Stream-like Handshake
  // Inputs
  input signed  [DATA_WIDTH-1:0] x_start, // Initial X (Amp / Gain)
  input signed  [DATA_WIDTH-1:0] y_start, // Initial Y (Usually 0)
  input signed  [ANGLE_WIDTH-1:0] angle,  // Target Phase (Normalized)
  input                          valid_i, // Input valid
  output                         ready_o, // Ready for input

  // Outputs
  output signed [DATA_WIDTH-1:0] sin,     // Sine output
  output signed [DATA_WIDTH-1:0] cos,     // Cosine output
  output                         valid_o, // Output valid
  input                          ready_i  // Downstream ready
);

//-----------------------------------------------------------------------------
// Core Logic
//-----------------------------------------------------------------------------

//-----------------------------------------------------------------------------
// Internal Bit Width
//-----------------------------------------------------------------------------
// Extend width for headroom and precision:
// 1. +2 bits: Accommodate Gain (~1.647) and transients.
// 2. +GUARD_BITS: Prevent truncation error accumulation.
localparam INTERNAL_WIDTH = DATA_WIDTH + GUARD_BITS + 2;

//-----------------------------------------------------------------------------
// Atan Table Generation (Compile-time)
//-----------------------------------------------------------------------------
// Stores atan(2^-i) values normalized to input angle scale.
wire signed [ANGLE_WIDTH-1:0] atan_table [0:ITERATIONS];

genvar k;
generate
  for (k = 0; k <= ITERATIONS; k++) begin : calc_atan
    // Calculate true atan value
    localparam real ATAN_VAL = $atan(2.0**(-k));
    
    // Scale factor: Total range (2^ANGLE_WIDTH) = 2*PI radians.
    localparam real SCALE = (2.0**ANGLE_WIDTH) / 6.28318530718;
    
    // Convert to hardware integer format
    assign atan_table[k] = $rtoi(ATAN_VAL * SCALE);
  end
endgenerate

wire [1:0] quadrant = angle[ANGLE_WIDTH-1:ANGLE_WIDTH-2];

// Common Pre-rotation Logic
reg signed [INTERNAL_WIDTH-1:0] x_pre;
reg signed [INTERNAL_WIDTH-1:0] y_pre;
reg signed [ANGLE_WIDTH-1:0]    z_pre;

always @(*) begin
   case(quadrant)
   2'b00, 2'b11: begin // Q1/Q4
      x_pre = { {2{x_start[DATA_WIDTH-1]}}, x_start, {GUARD_BITS{1'b0}} };
      y_pre = { {2{y_start[DATA_WIDTH-1]}}, y_start, {GUARD_BITS{1'b0}} };
      z_pre = angle;
   end
   2'b01: begin // Q2
      x_pre = -{ {2{y_start[DATA_WIDTH-1]}}, y_start, {GUARD_BITS{1'b0}} };
      y_pre =  { {2{x_start[DATA_WIDTH-1]}}, x_start, {GUARD_BITS{1'b0}} };
      z_pre = {2'b00, angle[ANGLE_WIDTH-3:0]}; 
   end
   2'b10: begin // Q3
      x_pre =  { {2{y_start[DATA_WIDTH-1]}}, y_start, {GUARD_BITS{1'b0}} };
      y_pre = -{ {2{x_start[DATA_WIDTH-1]}}, x_start, {GUARD_BITS{1'b0}} };
      z_pre = {2'b11, angle[ANGLE_WIDTH-3:0]}; 
   end
   default: begin
      x_pre = '0; y_pre = '0; z_pre = '0;
   end
   endcase
end

generate
if (PIPELINE) begin : gen_pipeline
    // Pipeline Registers
    reg signed [INTERNAL_WIDTH-1:0] x [0:ITERATIONS];
    reg signed [INTERNAL_WIDTH-1:0] y [0:ITERATIONS];
    reg signed [ANGLE_WIDTH-1:0]    z [0:ITERATIONS];
    reg [ITERATIONS:0]              valid_pipe;

    // Control Logic
    wire enable = (ready_i || !valid_o);
    assign ready_o = enable;
    assign valid_o = valid_pipe[ITERATIONS];

    always @(posedge clock) begin
        if (reset) valid_pipe <= {(ITERATIONS+1){1'b0}};
        else if (enable) valid_pipe <= {valid_pipe[ITERATIONS-1:0], valid_i};
    end

    // Pre-rotation
    always @(posedge clock) begin 
       if (enable) begin
           x[0] <= x_pre;
           y[0] <= y_pre;
           z[0] <= z_pre;
       end
    end

    // Iterations
    genvar i;
    for (i=0; i<ITERATIONS; i=i+1) begin: stage
       wire z_sign = z[i][ANGLE_WIDTH-1];
       wire signed [INTERNAL_WIDTH-1:0] x_shr = x[i] >>> i;
       wire signed [INTERNAL_WIDTH-1:0] y_shr = y[i] >>> i;

       always @(posedge clock) begin
         if (enable) begin
             if(z_sign) begin
                 x[i+1] <= x[i] + y_shr;
                 y[i+1] <= y[i] - x_shr;
                 z[i+1] <= z[i] + atan_table[i];
             end else begin
                 x[i+1] <= x[i] - y_shr;
                 y[i+1] <= y[i] + x_shr;
                 z[i+1] <= z[i] - atan_table[i];
             end
         end
       end
    end

    // Output
    assign cos = x[ITERATIONS] >>> GUARD_BITS;
    assign sin = y[ITERATIONS] >>> GUARD_BITS;

end else begin : gen_iterative
    // ITERATIVE IMPLEMENTATION (Single Cycle Mode)
    reg signed [INTERNAL_WIDTH-1:0] x_reg,y_reg;
    reg signed [ANGLE_WIDTH-1:0]    z_reg;
    reg                             valid_reg;
    reg                             busy;
    reg [$clog2(ITERATIONS):0]      cnt; // Sufficient width
    reg  signed [DATA_WIDTH-1:0]    sin_reg,cos_reg;
    wire signed [INTERNAL_WIDTH-1:0] x_shr = x_reg >>> cnt;
    wire signed [INTERNAL_WIDTH-1:0] y_shr = y_reg >>> cnt;
    wire                            z_sign = z_reg[ANGLE_WIDTH-1];

    always @(posedge clock) begin
        if (reset) begin
            busy <= 0;
            valid_reg <= 0;
            cnt <= 0;
            x_reg <= 0; y_reg <= 0; z_reg <= 0;
        end else begin
            // Handshake output
            if (valid_o && ready_i) begin
                valid_reg <= 0;
            end

            if (!busy) begin
                // Load and Pre-rotate
                if (valid_i && ready_o) begin
                    busy <= 1;
                    cnt <= 0;
                    x_reg <= x_pre;
                    y_reg <= y_pre;
                    z_reg <= z_pre;
                end
            end else begin
                // Iterations
                if (z_sign) begin
                    x_reg <= x_reg + y_shr;
                    y_reg <= y_reg - x_shr;
                    z_reg <= z_reg + atan_table[cnt];
                end else begin
                    x_reg <= x_reg - y_shr;
                    y_reg <= y_reg + x_shr;
                    z_reg <= z_reg - atan_table[cnt];
                end

                if (cnt == ITERATIONS - 1) begin
                    busy <= 0;
                    valid_reg <= 1;
                    cos_reg <= x_reg >>> GUARD_BITS;
                    sin_reg <= y_reg >>> GUARD_BITS;
                end else begin
                    cnt <= cnt + 1;
                end
            end
        end
    end
    assign ready_o = !busy && !valid_reg; 
    assign valid_o = valid_reg;
    // Output
    assign cos = cos_reg;
    assign sin = sin_reg;
end
endgenerate

endmodule



