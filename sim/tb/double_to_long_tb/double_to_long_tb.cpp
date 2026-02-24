/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        double_to_long_tb.cpp
 * @brief       double_to_long Testbench (C++) — multi-value test
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              double_to_long module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vdouble_to_long.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>
#include <cmath>
#include <limits>

static uint64_t double_to_bits(double f) {
    union { double f; uint64_t u; } u;
    u.f = f;
    return u.u;
}

static int64_t truncate_to_long(double f) {
    if (std::isnan(f)) return 0;
    if (std::isinf(f)) return 0;
    const int64_t MAX_VAL = 9223372036854775807LL;
    const int64_t MIN_VAL = -9223372036854775807LL - 1;
    if (f > (double)MAX_VAL) return MIN_VAL;
    if (f < (double)MIN_VAL) return MIN_VAL;
    return (int64_t)f;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vdouble_to_long* top = new Vdouble_to_long;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    top->clock = 0;
    top->reset = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->double_i = 0;

    bool ready_double = 0;
    bool valid_long = 0;
    int64_t result = 0;
    uint32_t send_cnt = 0;
    uint32_t recv_cnt = 0;
    const int max_sim_time = 700;
    int sim_time = 0;
    int clk_count = 0;

    const int NUM_TESTS = 12;
    double test_values[NUM_TESTS] = {
        3.14159265358979,
        -2.71828182845904,
        1000000.12345,
        -123456789.98765,
        0.999999999,
        -0.000001,
        1e10,
        -1e15,
        922337203685477.0,
        -922337203685477.0,
        0.0,
        -0.0
    };
    int64_t expected[NUM_TESTS] = {
        3,
        -2,
        1000000,
        -123456789,
        0,
        0,
        10000000000LL,
        -1000000000000000LL,
        922337203685477LL,
        -922337203685477LL,
        0,
        0
    };

    std::cout << "=== double_to_long Testbench ===" << std::endl;
    std::cout << "Sending " << NUM_TESTS << " test values..." << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clock = !top->clock;

        if (sim_time == 10) top->reset = 0;
        if (top->clock) clk_count++;

        if (top->clock)
        {
            ready_double = top->ready_o;
            valid_long = top->valid_o;
            result = top->long_o;
        }

        top->eval();

        if (top->clock && !top->reset) {
            if (ready_double) {
                top->valid_i = 0;
                if (send_cnt < NUM_TESTS) {
                    top->double_i = double_to_bits(test_values[send_cnt]);
                    top->valid_i = 1;
                    std::cout << "Sent[" << send_cnt << "]: " << test_values[send_cnt]
                              << " (expected: " << expected[send_cnt] << ")" << std::endl;
                    send_cnt++;
                }
            }
            if (valid_long && top->ready_i) {
                if (recv_cnt < NUM_TESTS) {
                    std::cout << "Recv[" << recv_cnt << "]: " << result
                              << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                    if (result != expected[recv_cnt]) {
                        std::cout << "ERROR: Mismatch at index " << recv_cnt << "!" << std::endl;
                    }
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
