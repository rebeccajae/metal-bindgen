// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Logging
import Testing

@testable import metal_bindgen

@Suite struct MetalParserTests {

    // MARK: - Low-level Parsing Utilities

    func createParser() -> MetalParser {
        var logger = Logger(label: "foo.test")
        // This should produce no output.
        logger.logLevel = .critical
        return MetalParser(logger: logger)
    }

    @Test func testSplitParametersSimple() {
        let parser = self.createParser()
        let paramString =
            "device const float* matrix [[buffer(0)]], uint index [[thread_position_in_grid]]"

        #expect(
            parser.splitParameters(paramString) == [
                "device const float* matrix [[buffer(0)]]",
                "uint index [[thread_position_in_grid]]",
            ]
        )
    }

    @Test func testExtractBufferIndex() {
        let parser = self.createParser()
        let bindValue = "buffer(0)"

        #expect(parser.extractBufferIndex(from: bindValue) == 0)
    }

    @Test func testFindParameterBounds() {
        let parser = self.createParser()
        let signature =
            "kernel void foo(device float* in [[buffer(0)]], device float* out [[buffer(1)]]) {"

        if let (start, end) = parser.findParameterBounds(in: signature) {
            // Yuck.
            let startOffset = signature.distance(
                from: signature.startIndex,
                to: start
            )
            let endOffset = signature.distance(
                from: signature.startIndex,
                to: end
            )

            #expect(startOffset == 16)
            #expect(endOffset == 79)
        }
    }

    // MARK: - Annotation Parsing

    @Test func testParseBindingArgs() {
        let parser = self.createParser()
        let args = "in: MPSMatrix, out: MPSMatrix"

        let binding = parser.parseBindingArgs(args)
        #expect(binding.count == 2)
        #expect(binding[0].0 == "in")
        #expect(binding[0].1 == "MPSMatrix")
        #expect(binding[1].0 == "out")
        #expect(binding[1].1 == "MPSMatrix")
    }

    @Test func testParseBindValueArgs() {
        let parser = self.createParser()
        let args = "count: UInt32, matrix.rows * matrix.columns"

        let binding = parser.parseBindValueArgs(args)

        guard case .swiftBindValue(let name, let type, let expr) = binding
        else {
            Issue.record(
                "Expected swiftBindValue, got \(String(describing: binding))"
            )
            return
        }

        #expect(name == "count")
        #expect(type == "UInt32")
        #expect(expr == "matrix.rows * matrix.columns")
    }

    @Test func testParseEnsureArgs() {
        let parser = self.createParser()
        let args = "matrix.columns == matrix.rows, \"Matrix must be square\""

        let binding = parser.parseEnsureArgs(args)

        guard case .swiftEnsure(let cond, let error) = binding else {
            Issue.record(
                "Expected swiftEnsure, got \(String(describing: binding))"
            )
            return
        }

        #expect(cond == "matrix.columns == matrix.rows")
        #expect(error == "\"Matrix must be square\"")
    }

    @Test func testParseThreadgroupGeometryArgs() {
        let parser = self.createParser()
        let args = "(32, 2, 1)"

        let binding = parser.parseThreadgroupGeometryArgs(args)

        guard case .swiftThreadgroupGeometry(let x, let y, let z) = binding
        else {
            Issue.record(
                "Expected swiftThreadgroupGeometry, got \(String(describing: binding))"
            )
            return
        }

        #expect(x == 32)
        #expect(y == 2)
        #expect(z == 1)
    }
    
    @Test func testParseGridSizeArgs() {
        let parser = self.createParser()
        let args = "(32, 2, 1)"

        let binding = parser.parseGridSizeArgs(args)

        guard case .swiftGridSize(let x, let y, let z) = binding
        else {
            Issue.record(
                "Expected swiftGridSize, got \(String(describing: binding))"
            )
            return
        }

        #expect(x == "32")
        #expect(y == "2")
        #expect(z == "1")
    }

    @Test func testParseAnnotationSwiftBinding() {
        let parser = self.createParser()
        let line = "// @swift_binding(in: MPSMatrix, out: MPSMatrix)"

        let binding = parser.parseAnnotation(line)

        guard case .swiftBinding(let values) = binding
        else {
            Issue.record(
                "Expected swiftBinding, got \(String(describing: binding))"
            )
            return
        }

        #expect(values[0].0 == "in")
        #expect(values[0].1 == "MPSMatrix")
        #expect(values[1].0 == "out")
        #expect(values[1].1 == "MPSMatrix")
    }

    @Test func testParseAnnotationSwiftBindValue() {
        let parser = self.createParser()
        let line =
            "// @swift_bind_value(count: UInt32, matrix.rows * matrix.columns)"

        let binding = parser.parseAnnotation(line)

        guard case .swiftBindValue(let name, let type, let expr) = binding
        else {
            Issue.record(
                "Expected swiftBindValue, got \(String(describing: binding))"
            )
            return
        }

        #expect(name == "count")
        #expect(type == "UInt32")
        #expect(expr == "matrix.rows * matrix.columns")
    }

    @Test func testParseAnnotationSwiftEnsure() {
        let parser = self.createParser()
        let line =
            "// @swift_ensure(matrix.columns == matrix.rows, \"Matrix must be square\")"

        let binding = parser.parseAnnotation(line)

        guard case .swiftEnsure(let cond, let error) = binding else {
            Issue.record(
                "Expected swiftEnsure, got \(String(describing: binding))"
            )
            return
        }

        #expect(cond == "matrix.columns == matrix.rows")
        #expect(error == "\"Matrix must be square\"")
    }

    @Test func testParseAnnotationSwiftThreadgroupGeometry() {
        let parser = self.createParser()
        let line = "// @swift_threadgroup_geometry(32, 2, 1)"

        let binding = parser.parseAnnotation(line)

        guard case .swiftThreadgroupGeometry(let x, let y, let z) = binding
        else {
            Issue.record(
                "Expected swiftThreadgroupGeometry, got \(String(describing: binding))"
            )
            return
        }

        #expect(x == 32)
        #expect(y == 2)
        #expect(z == 1)
    }
    
    @Test func testParseAnnotationGridSize() {
        let parser = self.createParser()
        let line = "// @swift_grid_size(32, 2, 1)"

        let binding = parser.parseAnnotation(line)

        guard case .swiftGridSize(let x, let y, let z) = binding
        else {
            Issue.record(
                "Expected swiftGridSize, got \(String(describing: binding))"
            )
            return
        }

        #expect(x == "32")
        #expect(y == "2")
        #expect(z == "1")
    }

    @Test func testParseAnnotationSwiftFunctionName() {
        let parser = self.createParser()
        let line = "// @swift_function_name(AddTwo)"

        let binding = parser.parseAnnotation(line)

        guard case .swiftFunctionName(let fname) = binding else {
            Issue.record(
                "Expected swiftFunctionName, got \(String(describing: binding))"
            )
            return
        }

        #expect(fname == "AddTwo")
    }

    // MARK: - Parameter Parsing

    @Test func testParseKernelParameter() {
        let parser = self.createParser()
        let line = "device const float* matrix [[buffer(0)]]"

        let parameter = parser.parseKernelParameter(line)!
        #expect(parameter.name == "matrix")
        #expect(parameter.type == "device const float*")
        #expect(parameter.bufferIndex == 0)
        #expect(parameter.bindpoint == "buffer(0)")
    }

    @Test func testParseKernelParameters() {
        let parser = self.createParser()
        let line =
            "device const float* matrix [[buffer(0)]], uint index [[thread_position_in_grid]]"

        let parameters = parser.parseKernelParameters(line)

        #expect(parameters.count == 2)

        #expect(parameters[0].name == "matrix")
        #expect(parameters[0].type == "device const float*")
        #expect(parameters[0].bufferIndex == 0)
        #expect(parameters[0].bindpoint == "buffer(0)")
        #expect(parameters[1].name == "index")
        #expect(parameters[1].type == "uint")
        #expect(parameters[1].bufferIndex == nil)
        #expect(parameters[1].bindpoint == "thread_position_in_grid")
    }

    // MARK: - Kernel Signature Parsing

    @Test func testParseKernelSignature() {
        let parser = self.createParser()
        let line =
            "kernel void add_two(device const float* matrix [[buffer(0)]], uint index [[thread_position_in_grid]])"

        let signature = parser.parseKernelSignature(from: line)!

        #expect(signature.name == "add_two")
        #expect(signature.parameters[0].name == "matrix")
        #expect(signature.parameters[0].type == "device const float*")
        #expect(signature.parameters[0].bufferIndex == 0)
        #expect(signature.parameters[0].bindpoint == "buffer(0)")
        #expect(signature.parameters[1].name == "index")
        #expect(signature.parameters[1].type == "uint")
        #expect(signature.parameters[1].bufferIndex == nil)
        #expect(signature.parameters[1].bindpoint == "thread_position_in_grid")
    }

    // MARK: - Main Parsing Entry Point

    @Test func testParseKernels() throws {
        let parser = self.createParser()
        let input = """
            // @swift_function_name(AddTwo)
            // @swift_binding(matrix: MPSMatrix)
            // @swift_threadgroup_geometry(32, 1, 1)
            kernel void add_two(device const float* matrix [[buffer(0)]], uint index [[thread_position_in_grid]]) {
            // omitted
            }
            """

        let parsed = try parser.parseKernels(from: input)
        #expect(parsed.count == 1)
        let signature = parsed[0]

        #expect(signature.name == "add_two")
        #expect(signature.parameters[0].name == "matrix")
        #expect(signature.parameters[0].type == "device const float*")
        #expect(signature.parameters[0].bufferIndex == 0)
        #expect(signature.parameters[0].bindpoint == "buffer(0)")
        #expect(signature.parameters[1].name == "index")
        #expect(signature.parameters[1].type == "uint")
        #expect(signature.parameters[1].bufferIndex == nil)
        #expect(signature.parameters[1].bindpoint == "thread_position_in_grid")
    }
}
