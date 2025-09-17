// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Foundation
import Logging

struct KernelGenerator {
    private let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    // MARK: - Helper functions

    private func logKernelInfo(kernel: KernelDefinition) {
        kernel.bufferParameters.forEach { param in
            logger.debug(
                "\(param.name): \(param.type) [buffer(\(param.bufferIndex!))]"
            )
        }

        kernel.swiftBindings.forEach { name, type in
            logger.debug("\(name): \(type)")
        }

        kernel.valueBindings.forEach { name, type, expr in
            logger.debug("\(name): \(type) = \(expr)")
        }
    }

    // MARK: - Generation functions

    internal func generateBufferBinding(name: String, type: String, index: Int)
        -> String
    {
        switch type {
        case "MPSMatrix":
            return
                "    encoder.setBuffer(\(name).data, offset: 0, index: \(index))\n"
        case "MTLBuffer":
            return
                "    encoder.setBuffer(\(name), offset: 0, index: \(index))\n"
        default:
            logger.error("Unsupported type bind: \(type) when binding \(name)")
            return ""
        }
    }

    internal func generateBufferBindings(for kernel: KernelDefinition) -> String {
        let sortedBufferParams = kernel.bufferParameters
            .sorted { $0.bufferIndex! < $1.bufferIndex! }

        let swiftBindings = kernel.swiftBindings
        let valueBindingNames = Set(kernel.valueBindings.map(\.0))

        return
            sortedBufferParams
            .enumerated()
            .compactMap { index, param -> String? in
                // Skip parameters handled by value bindings
                guard !valueBindingNames.contains(param.name),
                    index < swiftBindings.count
                else { return nil }

                let (swiftName, type) = swiftBindings[index]
                return generateBufferBinding(
                    name: swiftName,
                    type: type,
                    index: param.bufferIndex!
                )
            }
            .joined(separator: "\n")
    }

    internal func generateValueBindings(for kernel: KernelDefinition) -> String {
        return kernel.valueBindings
            .compactMap { name, type, expr -> String? in
                guard
                    let bufferParam = kernel.bufferParameters.first(where: {
                        $0.name == name
                    }),
                    let bufferIndex = bufferParam.bufferIndex
                else { return nil }

                return """
                        var \(name) = \(type)(\(expr))
                        encoder.setBytes(&\(name), length: MemoryLayout<\(type)>.size, index: \(bufferIndex))

                    """
            }
            .joined(separator: "\n")
    }

    internal func generateThreadgroupDispatch(for kernel: KernelDefinition) -> String {
        guard let (w, h, d) = kernel.threadgroupGeometry else {
            logger.warning(
                "No threadgroup geometry specified for kernel '\(kernel.name)'"
            )
            return """
                    // TODO: Add threadgroup dispatch configuration
                
                """
        }
        
        guard let (widthexpr, heightexpr, depthexpr) = kernel.gridSize else {
            logger.warning(
                "No grid size specified for kernel '\(kernel.name)'"
            )
            return """
                    let threadsPerThreadgroup = MTLSize(width: \(w), height: \(h), depth: \(d))
                    let threadgroupsPerGrid = MTLSize(width: 1, height: 1, depth: 1)
                    encoder.dispatchThreadgroups(threadgroupsPerGrid, threadsPerThreadgroup: threadsPerThreadgroup)
                
                """
        }
        
        return """
                let threadsPerThreadgroup = MTLSize(width: \(w), height: \(h), depth: \(d))
                
                let gridWidth = \(widthexpr)
                let gridHeight = \(heightexpr)
                let gridDepth = \(depthexpr)
                
                let threadgroupsPerGrid = MTLSize(
                    width: (gridWidth + threadsPerThreadgroup.width - 1) / threadsPerThreadgroup.width,
                    height: (gridHeight + threadsPerThreadgroup.height - 1) / threadsPerThreadgroup.height,
                    depth: (gridDepth + threadsPerThreadgroup.depth - 1) / threadsPerThreadgroup.depth
                )
                
                encoder.dispatchThreadgroups(threadgroupsPerGrid, threadsPerThreadgroup: threadsPerThreadgroup)
            
            """
    }

    internal func validateKernel(_ kernel: KernelDefinition) throws {
        let bufferParams = kernel.bufferParameters
        let swiftBindings = kernel.swiftBindings
        let valueBindings = kernel.valueBindings
        logKernelInfo(kernel: kernel)
        
        // Calculate buffer parameters that need Swift bindings
        let valueBindingNames = Set(valueBindings.map(\.0))
        let bufferParamsNeedingBindings = bufferParams.filter {
            !valueBindingNames.contains($0.name)
        }
        
        logger.debug(
            "Buffer params needing bindings: \(bufferParamsNeedingBindings.map(\.name))"
        )
        
        // Create sets for validation
        let swiftBindingNames = Set(swiftBindings.map { $0.0 })  // Extract first element of tuple (parameter name)
        let requiredBindingNames = Set(bufferParamsNeedingBindings.map(\.name))
        
        // Check for missing bindings
        let missingBindings = requiredBindingNames.subtracting(swiftBindingNames)
        guard missingBindings.isEmpty else {
            throw CodegenError.bindingMismatch(
                kernel.name,
                expected: bufferParamsNeedingBindings.count,
                actual: swiftBindings.count,
            )
        }
        
        // Check for extra/unused bindings
        let extraBindings = swiftBindingNames.subtracting(requiredBindingNames)
        if !extraBindings.isEmpty {
            logger.warning(
                "Kernel '\(kernel.name)' has unused Swift bindings: \(Array(extraBindings))"
            )
        }
        
        // Validate buffer indices are sequential and complete
        let sortedBufferIndices = bufferParams.compactMap(\.bufferIndex).sorted()
        let expectedIndices = Array(0..<bufferParams.count)
        guard sortedBufferIndices == expectedIndices else {
            throw CodegenError.invalidBufferIndices(
                kernel.name,
                sortedBufferIndices
            )
        }
        
        logger.debug(
            "Kernel '\(kernel.name)' validation passed - \(bufferParams.count) total buffer parameters, \(bufferParamsNeedingBindings.count) need Swift bindings, \(valueBindings.count) have computed values"
        )
    }

    // MARK: - Full generation functions

    private func generateSwiftFunction(for kernel: KernelDefinition) -> String {
        let functionName = kernel.swiftFunctionName
        let params = kernel.swiftBindings
            .map { "\($0.0): \($0.1)" }
            .joined(separator: ", ")

        var code = """
            func \(functionName)(\(params)) throws {
                // Pre-condition checks

            """

        code += kernel.annotations
            .compactMap { annotation -> String? in
                guard case .swiftEnsure(let condition, let message) = annotation
                else { return nil }
                let errorMessage =
                    message ?? "Precondition failed: \(condition)"
                return """
                        guard \(condition) else {
                            throw MetalKernelError.preconditionFailed("\(errorMessage)")
                        }

                    """
            }
            .joined(separator: "\n")

        code += """
                guard let commandBuffer = commandQueue.makeCommandBuffer(),
                      let encoder = commandBuffer.makeComputeCommandEncoder()
                else {
                    throw MetalKernelError.failedToCreateResources
                }
                encoder.setComputePipelineState(\(kernel.name)Pipeline)

            """

        code += generateBufferBindings(for: kernel)
        code += generateValueBindings(for: kernel)
        code += generateThreadgroupDispatch(for: kernel)

        code += """
                encoder.endEncoding()
                commandBuffer.commit()
                commandBuffer.waitUntilCompleted()
            }
            """
        return code
    }

    // MARK: - Public Interface

    func generateKernels(_ kernels: [KernelDefinition]) throws -> String {
        try kernels.forEach(validateKernel)

        let bindings =
            kernels
            .map(generateSwiftFunction)
            .joined(separator: "\n")

        logger.debug("Generated \(kernels.count) kernels")
        return bindings
    }

    func generateSwiftClass(_ kernels: [KernelDefinition], className: String)
        throws -> String
    {
        let pipelineStates =
            kernels
            .map { "  private let \($0.name)Pipeline: MTLComputePipelineState" }
            .joined(separator: "\n")

        let pipelineInitializers =
            kernels
            .map {
                "  self.\($0.name)Pipeline = try Self.makePipeline(device: device, library: library, functionName: \"\($0.name)\")"
            }
            .joined(separator: "\n")

        let classBodies = try generateKernels(kernels)

        return """
            // Class generated by metal-bindgen.
            // DO NOT EDIT.
            import Metal
            import MetalPerformanceShaders
            
            enum MetalKernelError: Error {
                case functionNotFound(String)
                case pipelineCreationFailed(String, Error)
                case failedToCreateResources
                case invalidBufferConfiguration(String)
                case executionFailed(String, Error)
                case invalidDispatchConfiguration(String)
            }

            extension MetalKernelError: LocalizedError {
                var errorDescription: String? {
                    switch self {
                    case .functionNotFound(let functionName):
                        return "Metal function '\\(functionName)' not found in library"
                    case .pipelineCreationFailed(let functionName, let underlyingError):
                        return "Failed to create pipeline for function '\\(functionName)': \\(underlyingError.localizedDescription)"
                    case .failedToCreateResources:
                        return "Failed to create Metal command buffer or encoder"
                    case .invalidBufferConfiguration(let description):
                        return "Invalid buffer configuration: \\(description)"
                    case .executionFailed(let kernelName, let underlyingError):
                        return "Kernel '\\(kernelName)' execution failed: \\(underlyingError.localizedDescription)"
                    case .invalidDispatchConfiguration(let description):
                        return "Invalid dispatch configuration: \\(description)"
                    }
                }
            }

            final class \(className) {
                let device: MTLDevice
                let commandQueue: MTLCommandQueue
                let library: MTLLibrary

            \(pipelineStates)

                init(device: MTLDevice, commandQueue: MTLCommandQueue, library: MTLLibrary) throws {
                    self.device = device
                    self.commandQueue = commandQueue
                    self.library = library
            \(pipelineInitializers)
                }

                private static func makePipeline(
                    device: MTLDevice,
                    library: MTLLibrary,
                    functionName: String
                ) throws -> MTLComputePipelineState {
                    guard let function = library.makeFunction(name: functionName) else {
                        throw MetalKernelError.functionNotFound(functionName)
                    }

                    do {
                        return try device.makeComputePipelineState(function: function)
                    } catch {
                        throw MetalKernelError.pipelineCreationFailed(functionName, error)
                    }
                }

            \(classBodies)
            }
            """
    }
}
