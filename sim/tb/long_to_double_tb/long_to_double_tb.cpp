/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        long_to_double_tb.cpp
 * @brief       long_to_double Testbench (C++) — reliable test
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              long_to_double module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vlong_to_double.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>
#include <cmath>

static uint64_t double_to_bits(double d) {
    union { double d; uint64_t u; } u;
    u.d = d;
    return u.u;
}

static bool compare_double(double a, double b) {
    if (a == b) return true;
    double diff = std::fabs(a - b);
    double max_val = std::fabs(a) > std::fabs(b) ? std::fabs(a) : std::fabs(b);
    return diff < 1.0 || diff / max_val < 0.001;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vlong_to_double* top = new Vlong_to_double;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    top->clk = 0;
    top->rst = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->long_i = 0;

    bool has_pending = false;
    uint64_t pending_value = 0;
    uint32_t pending_idx = 0;

    bool valid_double = 0;
    uint64_t result = 0;
    int pass_cnt = 0;
    int fail_cnt = 0;
    const int max_sim_time = 2000;
    int sim_time = 0;

    const int NUM_TESTS = 10;
    int64_t test_values[NUM_TESTS] = {0, 1, -1, 100, -100, 1234567890123LL, -9876543210987LL, 
                                       9223372036854775807LL, -9223372036854775807LL - 1, 42};
    double expected[NUM_TESTS] = {0.0, 1.0, -1.0, 100.0, -100.0, 1234567890123.0, -9876543210987.0,
                                   9223372036854775807.0, -9223372036854775808.0, 42.0};

    int send_idx = 0;
    int recv_idx = 0;

    std::cout << "=== long_to_double Testbench ===" << std::endl;
    std::cout << "Sending " << NUM_TESTS << " test values..." << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clk = !top->clk;

        if (sim_time == 10) top->rst = 0;

        top->eval();

        if (top->clk) {
            valid_double = top->valid_o;
            result = top->double_o;
        }

        if (top->clk && !top->rst) {
            if (valid_double && top->ready_i && recv_idx < NUM_TESTS) {
                union { uint64_t u; double d; } u;
                u.u = result;
                bool pass = compare_double(u.d, expected[recv_idx]);
                if (pass) {
                    std::cout << "PASS[" << recv_idx << "]: got " << u.d << " (expected: " << expected[recv_idx] << ")" << std::endl;
                    pass_cnt++;
                } else {
                    std::cout << "FAIL[" << recv_idx << "]: got " << u.d << " (expected: " << expected[recv_idx] << ")" << std::endl;
                    fail_cnt++;
                }
                recv_idx++;
            }

            if (send_idx < NUM_TESTS && !has_pending && top->ready_o) {
                top->long_i = test_values[send_idx];
                top->valid_i = 1;
                has_pending = true;
                pending_idx = send_idx;
                std::cout << "Sent[" << send_idx << "]: " << test_values[send_idx] << " (expected double: " << expected[send_idx] << ")" << std::endl;
                send_idx++;
            }

            if (top->valid_o && top->ready_i && has_pending && pending_idx < recv_idx) {
                has_pending = false;
            }
        }

        tfp->dump(sim_time);
    }

    std::cout << "=== Test Complete ===" << std::endl;
    std::cout << "Received: " << recv_idx << " values" << std::endl;
    std::cout << "PASSED: " << pass_cnt << ", FAILED: " << fail_cnt << std::endl;

    tfp->close();
    delete tfp;
    delete top;

    return fail_cnt > 0 ? 1 : 0;
}
