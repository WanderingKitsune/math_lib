/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        cordic_tb.cpp
 * @brief       CORDIC Testbench (C++)
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              CORDIC module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2025/12/26  Initial release
 ******************************************************************************/

#include "Vcordic.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <iostream>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vcordic* top = new Vcordic;
    VerilatedVcdC* tfp = new VerilatedVcdC;

    top->trace(tfp, 100);
    tfp->open("waveform.vcd");

    // Initialize inputs
    top->clock = 0;
    top->reset = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->x_start = 19429;  // Amplitude setting approx 0dB
    top->y_start = 0;
    top->angle = 0;

    int sim_time = 0;
    const int max_sim_time = 200000;
    
    // 1kHz at 48kHz fs -> delta = 2^32 * (1000/48000) = 89478485
    vluint32_t phase_acc = 0;
    const vluint32_t phase_inc = 89478485; 

    std::cout << "Starting Simulation: 1kHz Sine Wave @ 48kHz Fs" << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clock = !top->clock;
        if (sim_time == 10) {
            top->reset = 0;
        }
        if (top->clock) {
            // Update Inputs on Rising Edge
            if (!top->reset) {
                top->valid_i = 1;
                top->angle = phase_acc;
            }
        }
        top->eval();
        if (top->clock) {
            // Check outputs / Update state on Rising Edge (Post-Eval)
            if (!top->reset) {
                if (top->valid_i && top->ready_o) {
                    phase_acc += phase_inc;
                }
            }
        }
        tfp->dump(sim_time);
    }

    tfp->close();
    delete tfp;
    delete top;
    std::cout << "Simulation finished at time " << sim_time << std::endl;
    return 0;
}
