/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        float_to_int_tb.cpp
 * @brief       float_to_int Testbench (C++) — multi-value test
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              float_to_int module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vfloat_to_int.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>

static uint32_t float_to_bits(float f) {
    union { float f; uint32_t u; } u;
    u.f = f;
    return u.u;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vfloat_to_int* top = new Vfloat_to_int;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    top->clock = 0;
    top->reset = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->float_i = 0;

    bool ready_float = 0;
    bool valid_int = 0;
    int32_t result = 0;
    uint32_t send_cnt = 0;
    uint32_t recv_cnt = 0;
    const int max_sim_time = 500;
    int sim_time = 0;
    int clk_count = 0;

    const int NUM_TESTS = 7;
    float test_values[NUM_TESTS] = {3.1415926f, -2.7f, 100.9f, -50.3f, 0.5f, 0.00456f, -987.654f};
    int32_t expected[NUM_TESTS] = {3, -2, 100, -50, 0, 0, -987};

    std::cout << "=== float_to_int Testbench ===" << std::endl;
    std::cout << "Sending " << NUM_TESTS << " test values..." << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clock = !top->clock;

        if (sim_time == 10) top->reset = 0;
        if (top->clock) clk_count++;

        /// get top outputs
        if (top->clock)
        {
            ready_float =  top->ready_o;
            valid_int = top->valid_o;
            result = top->int_o;
        }

        /// evaluate top module
        top->eval();

        /// update top inputs
        if (top->clock && !top->reset) {
            if (ready_float) {
                top->valid_i = 0;
                if (send_cnt < NUM_TESTS) {
                    top->float_i = float_to_bits(test_values[send_cnt]);
                    top->valid_i = 1;
                    std::cout << "Sent[" << send_cnt << "]: " << test_values[send_cnt] << " (expected: " << expected[send_cnt] << ")" << std::endl;
                    send_cnt++;
                }
            }
            if (valid_int && top->ready_i) {
                if (recv_cnt < NUM_TESTS) {
                    std::cout << "Recv[" << recv_cnt << "]: " << result << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                }
                recv_cnt++;
            }
            top->ready_i = !top->ready_i;
        }

        tfp->dump(sim_time);
    }

    std::cout << "=== Test Complete: " << recv_cnt << " values received ===" << std::endl;

    tfp->close();
    delete tfp;
    delete top;
}
