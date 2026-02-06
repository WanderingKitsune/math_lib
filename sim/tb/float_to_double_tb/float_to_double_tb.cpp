/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        float_to_double_tb.cpp
 * @brief       float_to_double Testbench (C++) — multi-value test
 ******************************************************************************/

#include "Vfloat_to_double.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>
#include <cmath>

static uint32_t float_to_bits(float f) {
    union { float f; uint32_t u; } u;
    u.f = f;
    return u.u;
}

static uint64_t double_to_bits(double d) {
    union { double d; uint64_t u; } u;
    u.d = d;
    return u.u;
}

static bool compare_double(double a, double b) {
    // Allow small relative error due to conversion precision
    if (a == b) return true;
    double diff = std::fabs(a - b);
    double max_val = std::fmax(std::fabs(a), std::fabs(b));
    return diff < 0.0001 || diff / max_val < 0.0001;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vfloat_to_double* top = new Vfloat_to_double;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    top->clock = 0;
    top->reset = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->float_i = 0;

    bool ready_float = 0;
    bool valid_double = 0;
    uint64_t result = 0;
    uint32_t send_cnt = 0;
    uint32_t recv_cnt = 0;
    int pass_cnt = 0;
    int fail_cnt = 0;
    const int max_sim_time = 200;
    int sim_time = 0;
    int clk_count = 0;

    const int NUM_TESTS = 10;
    float test_values[NUM_TESTS] = {0.0f, 1.0f, -1.0f, 3.1415926f, -2.71828f, 
                                     1.5f, -0.5f, 100.5f, -100.5f, 0.0001f};
    double expected[NUM_TESTS] = {0.0, 1.0, -1.0, 3.1415926, -2.71828, 
                                   1.5, -0.5, 100.5, -100.5, 0.0001};

    std::cout << "=== float_to_double Testbench ===" << std::endl;
    std::cout << "Sending " << NUM_TESTS << " test values..." << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clock = !top->clock;

        if (sim_time == 10) top->reset = 0;
        if (top->clock) clk_count++;

        /// get top outputs
        if (top->clock)
        {
            ready_float = top->ready_o;
            valid_double = top->valid_o;
            result = top->double_o;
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
                    std::cout << "Sent[" << send_cnt << "]: " << test_values[send_cnt] << " (expected double: " << expected[send_cnt] << ")" << std::endl;
                    send_cnt++;
                }
            }
            if (valid_double && top->ready_i) {
                if (recv_cnt < NUM_TESTS) {
                    union { uint64_t u; double d; } u;
                    u.u = result;
                    bool pass = compare_double(u.d, expected[recv_cnt]);
                    if (pass) {
                        std::cout << "PASS[" << recv_cnt << "]: got " << u.d << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                        pass_cnt++;
                    } else {
                        std::cout << "FAIL[" << recv_cnt << "]: got " << u.d << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                        fail_cnt++;
                    }
                }
                recv_cnt++;
            }
            top->ready_i = !top->ready_i;
        }

        tfp->dump(sim_time);
    }

    std::cout << "=== Test Complete ===" << std::endl;
    std::cout << "Received: " << recv_cnt << " values" << std::endl;
    std::cout << "PASSED: " << pass_cnt << ", FAILED: " << fail_cnt << std::endl;

    tfp->close();
    delete tfp;
    delete top;

    return fail_cnt > 0 ? 1 : 0;
}
