// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Testing

@testable import metal_bindgen

@Suite struct TypesTests {
    @Test func testBufferParameters() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [
                KernelParameter(
                    name: "name",
                    type: "type",
                    bufferIndex: 1,
                    bindpoint: "buffer(1)"
                ),
                KernelParameter(
                    name: "name2",
                    type: "type2",
                    bufferIndex: nil,
                    bindpoint: "thread_position_in_grid"
                ),
            ],
            annotations: []
        )

        #expect(kd.bufferParameters.count == 1)

        let bufferParam = kd.bufferParameters.first!
        #expect(bufferParam.name == "name")
        #expect(bufferParam.type == "type")
        #expect(bufferParam.bufferIndex == 1)
        #expect(bufferParam.bindpoint == "buffer(1)")
    }

    @Test func testSwiftBindings() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftThreadgroupGeometry(32, 1, 1),
            ]
        )

        #expect(kd.swiftBindings.count == 1)

        let binding = kd.swiftBindings.first!
        #expect(binding.0 == "name")
        #expect(binding.1 == "type")
    }

    @Test func testValueBindings() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftThreadgroupGeometry(32, 1, 1),
            ]
        )

        #expect(kd.valueBindings.count == 1)

        let valueBinding = kd.valueBindings.first!
        #expect(valueBinding.0 == "name")
        #expect(valueBinding.1 == "type")
        #expect(valueBinding.2 == "expr")
    }

    @Test func testSwiftFunctionNameDefault() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftThreadgroupGeometry(32, 1, 1),
            ]
        )

        #expect(kd.swiftFunctionName == "Name")
    }

    @Test func testSwiftFunctionNameExplicit() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftThreadgroupGeometry(32, 1, 1),
                .swiftFunctionName("FunctionName"),
            ]
        )

        #expect(kd.swiftFunctionName == "FunctionName")
    }

    @Test func testThreadgroupGeometry() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftThreadgroupGeometry(32, 1, 1),
            ]
        )

        #expect(kd.threadgroupGeometry != nil)

        let geometry = kd.threadgroupGeometry!
        #expect(geometry.0 == 32)
        #expect(geometry.1 == 1)
        #expect(geometry.2 == 1)
    }
    
    @Test func testGridSize() {
        let kd = KernelDefinition(
            name: "name",
            parameters: [],
            annotations: [
                .swiftBinding([("name", "type")]),
                .swiftBindValue("name", "type", "expr"),
                .swiftGridSize("32", "1", "1"),
            ]
        )

        #expect(kd.gridSize != nil)

        let geometry = kd.gridSize!
        #expect(geometry.0 == "32")
        #expect(geometry.1 == "1")
        #expect(geometry.2 == "1")
    }
}
