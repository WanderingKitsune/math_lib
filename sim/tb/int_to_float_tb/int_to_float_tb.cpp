/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        int_to_float_tb.cpp
 * @brief       int_to_float Testbench (C++) — multi-value test
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              int_to_float module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vint_to_float.h"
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

static bool compare_float(float a, float b) {
    // Allow small relative error due to conversion precision
    if (a == b) return true;
    float diff = std::fabs(a - b);
    float max_val = std::fmax(std::fabs(a), std::fabs(b));
    return diff < 0.01f || diff / max_val < 0.01f;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vint_to_float* top = new Vint_to_float;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    top->clk = 0;
    top->rst = 1;
    top->valid_i = 0;
    top->ready_i = 1;
    top->int_i = 0;

    bool ready_int = 0;
    bool valid_float = 0;
    uint32_t result = 0;
    uint32_t send_cnt = 0;
    uint32_t recv_cnt = 0;
    int pass_cnt = 0;
    int fail_cnt = 0;
    const int max_sim_time = 500;
    int sim_time = 0;
    int clk_count = 0;

    const int NUM_TESTS = 10;
    int32_t test_values[NUM_TESTS] = {0, 1, -1, 100, -100, 1234567, -987654, 2147483647, -2147483648, 42};
    float expected[NUM_TESTS] = {0.0f, 1.0f, -1.0f, 100.0f, -100.0f, 1234567.0f, -987654.0f, 2147483647.0f, -2147483648.0f, 42.0f};

    std::cout << "=== int_to_float Testbench ===" << std::endl;
    std::cout << "Sending " << NUM_TESTS << " test values..." << std::endl;

    while (!Verilated::gotFinish() && sim_time < max_sim_time) {
        sim_time++;
        top->clk = !top->clk;

        if (sim_time == 10) top->rst = 0;
        if (top->clk) clk_count++;

        /// evaluate top module
        top->eval();

        /// update top inputs and capture outputs
        if (top->clk && !top->rst) {
            ready_int = top->ready_o;
            valid_float = top->valid_o;
            result = top->float_o;

            if (ready_int) {
                top->valid_i = 0;
                if (send_cnt < NUM_TESTS) {
                    top->int_i = test_values[send_cnt];
                    top->valid_i = 1;
                    std::cout << "Sent[" << send_cnt << "]: " << test_values[send_cnt] << " (expected float: " << expected[send_cnt] << ")" << std::endl;
                    send_cnt++;
                }
            }
            if (valid_float && top->ready_i) {
                if (recv_cnt < NUM_TESTS) {
                    union { uint32_t u; float f; } u;
                    u.u = result;
                    bool pass = compare_float(u.f, expected[recv_cnt]);
                    std::cout << "  [recv[" << recv_cnt << "]] result=0x" << std::hex << result << std::dec
                              << " float=" << u.f << " expected=" << expected[recv_cnt] << std::endl;
                    if (pass) {
                        std::cout << "PASS[" << recv_cnt << "]: got " << u.f << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                        pass_cnt++;
                    } else {
                        std::cout << "FAIL[" << recv_cnt << "]: got 0x" << std::hex << result << std::dec << " = " << u.f << " (expected: " << expected[recv_cnt] << ")" << std::endl;
                        fail_cnt++;
                    }
                }
                recv_cnt++;
            }
            top->ready_i = 1;  // Always ready to receive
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
