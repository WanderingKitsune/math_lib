/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        double_to_float_tb.cpp
 * @brief       double_to_float Testbench (C++) - pure combinational
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              double_to_float module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vdouble_to_float.h"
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

static uint32_t float_to_bits(float f) {
    union { float f; uint32_t u; } u;
    u.f = f;
    return u.u;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vdouble_to_float* top = new Vdouble_to_float;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    int pass_cnt = 0;
    int fail_cnt = 0;

    const int NUM_TESTS = 14;
    uint64_t input_bits[NUM_TESTS] = {
        0x0000000000000000ULL,  // zero
        0x8000000000000000ULL,  // negative zero
        0x3FF0000000000000ULL, // 1.0
        0xBFF0000000000000ULL, // -1.0
        0x4059000000000000ULL, // 100.0
        0xC059000000000000ULL, // -100.0
        0x400921FB54442D18ULL, // pi
        0x4202A05F20000000ULL, // 1e10
        0x0010000000000000ULL, // min normal double
        0x3E30000000000000ULL, // small value
        0x7FF0000000000000ULL, // +inf
        0xFFF0000000000000ULL, // -inf
        0x7FF8000000000000ULL, // NaN (quiet)
        0x7FF0000000000001ULL, // NaN (signaling)
    };

    float expected[NUM_TESTS] = {
        0.0f,           // zero
        -0.0f,          // negative zero
        1.0f,           // 1.0
        -1.0f,          // -1.0
        100.0f,         // 100.0
        -100.0f,        // -100.0
        3.1415927f,     // pi (float precision)
        1e10f,          // 1e10
        0.0f,           // min normal double (underflows to 0 in float)
        1e-4f,          // small value
        INFINITY,       // +inf
        -INFINITY,      // -inf
        NAN,            // NaN
        NAN             // NaN (signaling becomes quiet in float)
    };

    std::cout << "=== double_to_float Testbench ===" << std::endl;
    std::cout << "Testing " << NUM_TESTS << " values..." << std::endl;

    for (int i = 0; i < NUM_TESTS; i++) {
        top->double_i = input_bits[i];
        top->eval();
        tfp->dump(i);

        uint32_t result = top->float_o;
        float exp_val = expected[i];

        union { uint32_t u; float f; } u;
        u.u = result;

        bool pass = false;
        if (std::isnan(exp_val)) {
            pass = std::isnan(u.f);
        } else if (std::isinf(exp_val)) {
            pass = std::isinf(u.f) && ((exp_val > 0) == (u.f > 0));
        } else {
            double diff = std::fabs(static_cast<double>(u.f) - static_cast<double>(exp_val));
            double rel_err = exp_val != 0 ? diff / std::fabs(static_cast<double>(exp_val)) : diff;
            pass = (diff < 1e-3) || (rel_err < 1e-6);
        }

        if (pass) {
            std::cout << "PASS[" << i << "]: 0x" << std::hex << input_bits[i]
                      << " -> " << std::dec << u.f << " (expected: " << exp_val << ")" << std::endl;
            pass_cnt++;
        } else {
            std::cout << "FAIL[" << i << "]: 0x" << std::hex << input_bits[i]
                      << " -> " << std::dec << u.f << " (expected: " << exp_val << ")" << std::endl;
            fail_cnt++;
        }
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
