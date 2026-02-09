//*****************************************************************************
// Copyright (C) 2025 WanderingKitsune. All rights reserved.
// SPDX-License-Identifier: MIT
//
// File:        int_to_float.v
// Description: 32-bit Integer to IEEE 754 Single-Precision Converter
//*****************************************************************************

module int_to_float
#(
   parameter PIPELINE = 0   // 0=State machine, 1=Pipeline
)
(
   input         clock,
   input         reset,
   input  [31:0] int_i,
   input         valid_i,
   output        ready_o,
   output [31:0] float_o,
   output        valid_o,
   input         ready_i
);

// CLZ function
function [4:0] clz;
   input [31:0] x;
   integer i;
   begin
      clz = 5'd0;
      for (i = 31; i >= 0; i = i - 1) begin
         if (x[i]) clz = i;
      end
   end
endfunction

generate
   if (PIPELINE) begin : gen_pipeline
      //==========================================================================
      // PIPELINE MODE: 4-stage with proper backpressure handling
      // Stage 0: Input capture
      // Stage 1: CLZ calculation
      // Stage 2: Shift and exponent calculation
      // Stage 3: Pack result
      //==========================================================================
      
      // Pipeline valid bits - track which stages have valid data
      reg [3:0] valid_pipe;
      
      // Stage 0 registers
      reg        s0_sign;
      reg [31:0] s0_abs;
      reg        s0_zero;
      
      // Stage 1 registers
      reg        s1_sign;
      reg [31:0] s1_abs;
      reg        s1_zero;
      reg [4:0]  s1_msb;
      
      // Stage 2 registers
      reg        s2_sign;
      reg        s2_zero;
      reg [7:0]  s2_exp;
      reg [31:0] s2_shifted;
      
      // Stage 3 registers (output)
      reg [31:0] s3_result;
      
      // CLZ is combinational logic on stage 0 output
      wire [4:0] msb_comb;
      assign msb_comb = clz(s0_abs);
      
      // Output assignments
      assign ready_o = ready_i || !valid_pipe[0];
      assign valid_o = valid_pipe[3];
      assign float_o = s3_result;
      
      // Sequential logic for pipeline
      always @(posedge clock) begin
         if (reset) begin
            valid_pipe <= 4'b0000;
            s0_sign <= 1'b0; s0_abs <= 32'd0; s0_zero <= 1'b0;
            s1_sign <= 1'b0; s1_abs <= 32'd0; s1_zero <= 1'b0; s1_msb <= 5'd0;
            s2_sign <= 1'b0; s2_zero <= 1'b0; s2_exp <= 8'd0; s2_shifted <= 32'd0;
            s3_result <= 32'd0;
         end else if (ready_i || !valid_pipe[3]) begin
            // Pipeline advances when downstream ready OR no valid output
            
            // Update valid bits - shift in new valid_i at stage 0
            valid_pipe <= {valid_pipe[2:0], valid_i};
            
            // Stage 0: Capture input data
            // Only update when ready_o is high (handled by valid_i condition above)
            s0_sign <= int_i[31];
            s0_abs  <= int_i[31] ? (~int_i + 1'b1) : int_i;
            s0_zero <= ~|int_i;
            
            // Stage 1: Compute CLZ on data from stage 0
            s1_sign <= s0_sign;
            s1_abs  <= s0_abs;
            s1_zero <= s0_zero;
            s1_msb  <= msb_comb;
            
            // Stage 2: Normalize and compute exponent
            s2_sign <= s1_sign;
            s2_zero <= s1_zero;
            if (s1_zero) begin
               s2_exp <= 8'd0;
               s2_shifted <= 32'd0;
            end else begin
               s2_exp <= 8'd127 + {3'b0, s1_msb};
               // Shift to normalize: move MSB to bit 30
               s2_shifted <= s1_abs << (5'd30 - s1_msb);
            end
            
            // Stage 3: Pack IEEE 754 float
            // Extract mantissa from bits [29:7] of shifted value
            if (s2_zero) begin
               s3_result <= 32'd0;
            end else begin
               s3_result <= {s2_sign, s2_exp, s2_shifted[29:7]};
            end
         end
      end
   end
   else begin : gen_fsm
      //==========================================================================
      // STATE MACHINE MODE: Iterative normalization
      //==========================================================================
      localparam GET_A     = 3'd0,
                 CONVERT_0 = 3'd1,
                 CONVERT_1 = 3'd2,
                 CONVERT_2 = 3'd3,
                 ROUND     = 3'd4,
                 PACK      = 3'd5,
                 PUT_Z     = 3'd6;

      reg [2:0]   state;
      reg [31:0]  input_reg;
      reg [31:0]  value;
      reg [23:0]  mantissa;
      reg [7:0]   remainder;
      reg [7:0]   exponent;
      reg         sign;
      reg         guard_bit;
      reg         round_bit;
      reg         sticky_bit;
      reg [31:0]  result;
      reg         result_valid;

      assign ready_o = (state == GET_A)? 1'b1 : 1'b0;
      assign valid_o = result_valid;
      assign float_o = result;

      always @(posedge clock) begin
         if (reset) begin
            state <= GET_A;
            input_reg <= 32'd0;
            result_valid <= 1'b0;
            result <= 32'd0;
         end else begin
            if (result_valid && ready_i) begin
               result_valid <= 1'b0;
            end

            case (state)
               GET_A: begin
                  if (ready_o && valid_i) begin
                     input_reg <= int_i;
                     state <= CONVERT_0;
                  end
               end

               CONVERT_0: begin
                  if (input_reg == 32'd0) begin
                     sign <= 1'b0;
                     mantissa <= 24'd0;
                     exponent <= -8'd127;
                     state <= PACK;
                  end else begin
                     value <= input_reg[31] ? (~input_reg + 1'b1) : input_reg;
                     sign <= input_reg[31];
                     state <= CONVERT_1;
                  end
               end

               CONVERT_1: begin
                  exponent <= 8'd31;
                  mantissa <= value[31:8];
                  remainder <= value[7:0];
                  state <= CONVERT_2;
               end

               CONVERT_2: begin
                  if (!mantissa[23]) begin
                     exponent <= exponent - 1'b1;
                     mantissa <= mantissa << 1;
                     mantissa[0] <= remainder[7];
                     remainder <= remainder << 1;
                  end else begin
                     guard_bit <= remainder[7];
                     round_bit <= remainder[6];
                     sticky_bit <= |remainder[5:0];
                     state <= ROUND;
                  end
               end

               ROUND: begin
                  if (guard_bit && (round_bit || sticky_bit || mantissa[0])) begin
                     mantissa <= mantissa + 1'b1;
                     if (mantissa == 24'hffffff) begin
                        exponent <= exponent + 1'b1;
                     end
                  end
                  state <= PACK;
               end

               PACK: begin
                  result[22:0] <= mantissa[22:0];
                  result[30:23] <= exponent + 8'd127;
                  result[31] <= sign;
                  state <= PUT_Z;
               end

               PUT_Z: begin
                  result_valid <= 1'b1;
                  if (result_valid && ready_i) begin
                     result_valid <= 1'b0;
                     state <= GET_A;
                  end
               end

               default: state <= GET_A;
            endcase
         end
      end
   end
endgenerate

endmodule
