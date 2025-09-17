// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

#include <metal_stdlib>
using namespace metal;

// @swift_binding(matrix: MPSMatrix, output: MPSMatrix)
// @swift_bind_value(count: UInt32, matrix.rows * matrix.columns)
// @swift_threadgroup_geometry(32, 1, 1)
kernel void add_two(device const float* matrix [[buffer(0)]],
                    device float* output [[buffer(1)]],
                    constant uint& count [[buffer(2)]],
                    uint index [[thread_position_in_grid]]) {
    // Bail if this thread index is larger than the number of items.
    if (index >= count) return;
    output[index] = matrix[index] + 2.0;
}

// @swift_function_name(AddThree)
// @swift_binding(matrix: MPSMatrix, output: MPSMatrix)
// @swift_bind_value(count: UInt32, matrix.rows * matrix.columns)
// @swift_threadgroup_geometry(32, 1, 1)
kernel void add_three(device const float* matrix [[buffer(0)]],
                    device float* output [[buffer(1)]],
                    constant uint& count [[buffer(2)]],
                    uint index [[thread_position_in_grid]]) {
    // Bail if this thread index is larger than the number of items.
    if (index >= count) return;
    output[index] = matrix[index] + 3.0;
}
