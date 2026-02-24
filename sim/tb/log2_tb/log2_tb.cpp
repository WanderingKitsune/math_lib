/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        log2_tb.cpp
 * @brief       log2 Testbench (C++) - $clog2 equivalent
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              log2 module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/23  Initial release
 ******************************************************************************/

#include "Vlog2.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vlog2* top = new Vlog2;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    int pass_cnt = 0;
    int fail_cnt = 0;
    int sim_time = 0;

    const int NUM_TESTS = 17;
    uint32_t test_values[NUM_TESTS] = {
        0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 255, 256, 1023, 1024, 1025,
        0x80000000, 0x7FFFFFFF
    };
    uint32_t expected[NUM_TESTS] = {
        0, 0, 1, 1, 2, 2, 2, 3, 3, 4, 7, 8, 9, 10, 10, 31, 30
    };

    std::cout << "=== log2 (clog2) Testbench ===" << std::endl;
    std::cout << "Testing " << NUM_TESTS << " values..." << std::endl;

    for (int i = 0; i < NUM_TESTS; i++) {
        top->data_i = test_values[i];
        top->eval();
        tfp->dump(sim_time);

        uint32_t result = top->log2_o;
        uint32_t exp = expected[i];
        bool pass = (result == exp);

        if (pass) {
            std::cout << "PASS[" << i << "]: 0x" << std::hex << test_values[i]
                      << " -> " << std::dec << result << " (expected: " << exp << ")" << std::endl;
            pass_cnt++;
        } else {
            std::cout << "FAIL[" << i << "]: 0x" << std::hex << test_values[i]
                      << " -> " << std::dec << result << " (expected: " << exp << ")" << std::endl;
            fail_cnt++;
        }

        sim_time++;
        tfp->dump(sim_time);
    }

    std::cout << "=== Test Complete ===" << std::endl;
    std::cout << "PASSED: " << pass_cnt << ", FAILED: " << fail_cnt << std::endl;

    if (fail_cnt > 0) {
        std::cout << "TEST FAILED" << std::endl;
    } else {
        std::cout << "TEST PASSED" << std::endl;
    }

    tfp->close();
    delete tfp;
    delete top;

    return fail_cnt > 0 ? 1 : 0;
}
