// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Logging
import Testing

@testable import metal_bindgen

@Suite struct KernelGeneratorTests {
    func createGenerator() -> KernelGenerator {
        var logger = Logger(label: "foo.test")
        // This should produce no output.
        logger.logLevel = .critical
        return KernelGenerator(logger: logger)
    }

    // MARK: - Generation functions

    @Test func testGenerateBufferBindingMPS() {
        let generator = createGenerator()
        #expect(
            generator.generateBufferBinding(
                name: "foo",
                type: "MPSMatrix",
                index: 0
            ) == "    encoder.setBuffer(foo.data, offset: 0, index: 0)\n"
        )
    }

    @Test func testGenerateBufferBindingMTL() {
        let generator = createGenerator()
        #expect(
            generator.generateBufferBinding(
                name: "foo",
                type: "MTLBuffer",
                index: 0
            ) == "    encoder.setBuffer(foo, offset: 0, index: 0)\n"
        )
    }

    @Test func testGenerateBufferBindings() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "mpsMatrix",
            parameters: [
                KernelParameter(
                    name: "input",
                    type: "float*",
                    bufferIndex: 0,
                    bindpoint: "buffer(0)"
                ),
                KernelParameter(
                    name: "output",
                    type: "float*",
                    bufferIndex: 1,
                    bindpoint: "buffer(1)"
                ),
            ],
            annotations: [
                .swiftBinding([
                    ("inputMatrix", "MPSMatrix"),
                    ("outputMatrix", "MPSMatrix"),
                ])
            ]
        )
        let expectedMPS =
            "    encoder.setBuffer(inputMatrix.data, offset: 0, index: 0)\n\n    encoder.setBuffer(outputMatrix.data, offset: 0, index: 1)\n"
        #expect(
            generator.generateBufferBindings(for: mpsMatrixKernel)
                == expectedMPS
        )
    }

    @Test func testGenerateValueBindings() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "mpsMatrix",
            parameters: [
                KernelParameter(
                    name: "count",
                    type: "constant uint& count",
                    bufferIndex: 0,
                    bindpoint: "buffer(0)"
                )
            ],
            annotations: [
                .swiftBindValue("count", "UInt32", "4")
            ]
        )

        let expectedMPS =
            "    var count = UInt32(4)\n    encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 0)\n"
        #expect(
            generator.generateValueBindings(for: mpsMatrixKernel) == expectedMPS
        )
    }
    
    @Test func testGenerateThreadgroupDispatchNoAnnotations() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "mpsMatrix",
            parameters: [],
            annotations: []
        )

        let expectedMPS = """
                    // TODO: Add threadgroup dispatch configuration
                
                """
        #expect(
            generator.generateThreadgroupDispatch(for: mpsMatrixKernel)
                == expectedMPS
        )
    }

    @Test func testGenerateThreadgroupDispatchGeomOnly() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "mpsMatrix",
            parameters: [],
            annotations: [
                .swiftThreadgroupGeometry(32, 1, 1)
            ]
        )

        let expectedMPS = """
                    let threadsPerThreadgroup = MTLSize(width: 32, height: 1, depth: 1)
                    let threadgroupsPerGrid = MTLSize(width: 1, height: 1, depth: 1)
                    encoder.dispatchThreadgroups(threadgroupsPerGrid, threadsPerThreadgroup: threadsPerThreadgroup)
                
                """
        #expect(
            generator.generateThreadgroupDispatch(for: mpsMatrixKernel)
                == expectedMPS
        )
    }

    @Test func testGenerateThreadgroupDispatchGeomAndGrid() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "mpsMatrix",
            parameters: [],
            annotations: [
                .swiftThreadgroupGeometry(32, 1, 1),
                .swiftGridSize("1", "1", "1"),
            ]
        )

        let expectedMPS = """
                let threadsPerThreadgroup = MTLSize(width: 32, height: 1, depth: 1)
                
                let gridWidth = 1
                let gridHeight = 1
                let gridDepth = 1
                
                let threadgroupsPerGrid = MTLSize(
                    width: (gridWidth + threadsPerThreadgroup.width - 1) / threadsPerThreadgroup.width,
                    height: (gridHeight + threadsPerThreadgroup.height - 1) / threadsPerThreadgroup.height,
                    depth: (gridDepth + threadsPerThreadgroup.depth - 1) / threadsPerThreadgroup.depth
                )
                
                encoder.dispatchThreadgroups(threadgroupsPerGrid, threadsPerThreadgroup: threadsPerThreadgroup)
            
            """
        #expect(
            generator.generateThreadgroupDispatch(for: mpsMatrixKernel)
                == expectedMPS
        )
    }
    
    @Test func testValidateKernelPasses() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "add_two",
            parameters: [
                KernelParameter(
                    name: "matrix",
                    type: "device const float*",
                    bufferIndex: Optional(0),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "output",
                    type: "device float*",
                    bufferIndex: Optional(1),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "count",
                    type: "constant uint&",
                    bufferIndex: Optional(2),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "index",
                    type: "uint",
                    bufferIndex: nil,
                    bindpoint: "thread_position_in_grid"
                ),
            ],
            annotations: [
                KernelAnnotation.swiftBinding([
                    ("matrix", "MPSMatrix"), ("output", "MPSMatrix"),
                ]),
                KernelAnnotation.swiftBindValue(
                    "count",
                    "UInt32",
                    "matrix.rows * matrix.columns"
                ),
                KernelAnnotation.swiftThreadgroupGeometry(
                    32,
                    1,
                    1
                ),
            ]
        )
        
        #expect(throws: Never.self) {
            try generator.validateKernel(mpsMatrixKernel)
        }
    }
    
    @Test func testValidateKernelFailsUnbound() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "add_two",
            parameters: [
                KernelParameter(
                    name: "matrix",
                    type: "device const float*",
                    bufferIndex: Optional(0),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "output",
                    type: "device float*",
                    bufferIndex: Optional(1),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "count",
                    type: "constant uint&",
                    bufferIndex: Optional(2),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "index",
                    type: "uint",
                    bufferIndex: nil,
                    bindpoint: "thread_position_in_grid"
                ),
            ],
            annotations: [
                KernelAnnotation.swiftBinding([
                    ("matrix", "MPSMatrix"), // Missing the output parameter
                ]),
                KernelAnnotation.swiftBindValue(
                    "count",
                    "UInt32",
                    "matrix.rows * matrix.columns"
                ),
                KernelAnnotation.swiftThreadgroupGeometry(
                    32,
                    1,
                    1
                ),
            ]
        )
    
        #expect(throws: CodegenError.self) {
            try generator.validateKernel(mpsMatrixKernel)
        }
    }
    
    @Test func testValidateKernelFailsBadIndices() {
        let generator = createGenerator()
        let mpsMatrixKernel = KernelDefinition(
            name: "add_two",
            parameters: [
                KernelParameter(
                    name: "matrix",
                    type: "device const float*",
                    bufferIndex: Optional(0),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "output",
                    type: "device float*",
                    bufferIndex: Optional(1),
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "count",
                    type: "constant uint&",
                    bufferIndex: Optional(4), // This should be 2
                    bindpoint: ""
                ),
                KernelParameter(
                    name: "index",
                    type: "uint",
                    bufferIndex: nil,
                    bindpoint: "thread_position_in_grid"
                ),
            ],
            annotations: [
                KernelAnnotation.swiftBinding([
                    ("matrix", "MPSMatrix"), ("output", "MPSMatrix"),
                ]),
                KernelAnnotation.swiftBindValue(
                    "count",
                    "UInt32",
                    "matrix.rows * matrix.columns"
                ),
                KernelAnnotation.swiftThreadgroupGeometry(
                    32,
                    1,
                    1
                ),
            ]
        )
    
        #expect(throws: CodegenError.self) {
            try generator.validateKernel(mpsMatrixKernel)
        }
    }
}
