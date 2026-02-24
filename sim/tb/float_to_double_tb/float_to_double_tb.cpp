/******************************************************************************
 * Copyright (C) 2025 WanderingKitsune. All rights reserved.
 * SPDX-License-Identifier: MIT
 *
 * @file        float_to_double_tb.cpp
 * @brief       float_to_double Testbench (C++) - pure combinational
 * @see         https://github.com/WanderingKitsune/math_lib
 *
 * @details     This file contains the C++ testbench for verifying the
 *              float_to_double module using Verilator.
 *
 * Modification History:
 * Ver   Who  Date        Changes
 * ----  ---- ----------  -----------------------------------------------------
 * 1.0        2026/02/05  Initial release
 ******************************************************************************/

#include "Vfloat_to_double.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <iostream>
#include <cmath>

static uint64_t float_to_bits(float f) {
    union { float f; uint32_t u; } u;
    u.f = f;
    return u.u;
}

static uint64_t double_to_bits(double d) {
    union { double d; uint64_t u; } u;
    u.d = d;
    return u.u;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);

    Vfloat_to_double* top = new Vfloat_to_double;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    int pass_cnt = 0;
    int fail_cnt = 0;

    const int NUM_TESTS = 13;
    float test_values[NUM_TESTS] = {
        0.0f,           // zero
        -0.0f,          // negative zero
        1.0f,           // 1.0
        -1.0f,          // -1.0
        100.0f,         // 100
        -100.0f,        // -100
        3.14159265f,    // pi
        1.234567e10f,   // large value
        1.17549435e-38f, // min normal
        0x00000001,     // min denormal (smallest positive)
        0x00800000,     // larger denormal
        INFINITY,       // infinity
        -INFINITY       // negative infinity
    };

    uint32_t input_bits[NUM_TESTS] = {
        0x00000000,  // zero
        0x80000000,  // negative zero
        0x3f800000,  // 1.0
        0xbf800000,  // -1.0
        0x42c80000,  // 100
        0xc2c80000,  // -100
        0x40490fdb,  // pi
        0x5037f6fe,  // large value
        0x00800000,  // min normal
        0x00000001,  // min denormal
        0x00400000,  // larger denormal
        0x7f800000,  // infinity
        0xff800000   // negative infinity
    };

    std::cout << "=== float_to_double Testbench ===" << std::endl;
    std::cout << "Testing " << NUM_TESTS << " values..." << std::endl;

    for (int i = 0; i < NUM_TESTS; i++) {
        top->float_i = input_bits[i];
        top->eval();
        tfp->dump(i);

        uint64_t result = top->double_o;

        union { uint64_t u; double d; } u;
        u.u = result;

        double input_float = *reinterpret_cast<float*>(&input_bits[i]);
        double expected = static_cast<double>(input_float);

        bool pass = false;
        if (std::isnan(expected)) {
            pass = std::isnan(u.d);
        } else if (std::isinf(expected)) {
            pass = std::isinf(u.d) && ((expected > 0) == (u.d > 0));
        } else {
            double diff = std::fabs(u.d - expected);
            double rel_err = expected != 0 ? diff / std::fabs(expected) : diff;
            pass = (diff < 1e-6) || (rel_err < 1e-9);
        }

        if (pass) {
            std::cout << "PASS[" << i << "]: 0x" << std::hex << input_bits
                      << " -> " << std::dec << u.d << " (expected: " << expected << ")" << std::endl;
            pass_cnt++;
        } else {
            std::cout << "FAIL[" << i << "]: 0x" << std::hex << input_bits
                      << " -> " << std::dec << u.d << " (expected: " << expected << ")" << std::endl;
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
