// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Foundation

struct KernelParameter {
    let name: String
    let type: String
    let bufferIndex: Int?  // nil for things like thread_position_in_grid
    let bindpoint: String
}

enum KernelAnnotation {
    case swiftBinding([(String, String)])  // (name, type) pairs
    case swiftBindValue(String, String, String)  // (paramName, paramType, valueExpression)
    case swiftEnsure(String, String?)  // (condition, optional message)
    case swiftFunctionName(String)  // Custom Swift function name
    case swiftThreadgroupGeometry(Int, Int, Int)  // (width, height, depth)
    case swiftGridSize(String, String, String) // (widthexpr, heightexpr, depthexpr)
    case unknown(String, String)  // (type, args)
}

struct KernelDefinition {
    let name: String
    let parameters: [KernelParameter]
    var annotations: [KernelAnnotation]

    // MARK: - Buffer parameters.

    var bufferParameters: [KernelParameter] {
        return parameters.filter { $0.bufferIndex != nil }
    }

    // MARK: - Annotation parameters.

    var swiftBindings: [(String, String)] {
        for annotation in annotations {
            if case .swiftBinding(let bindings) = annotation {
                return bindings
            }
        }
        return []
    }

    var valueBindings: [(String, String, String)] {
        var bindings: [(String, String, String)] = []
        for annotation in annotations {
            if case .swiftBindValue(let name, let type, let expr) = annotation {
                bindings.append((name, type, expr))
            }
        }
        return bindings
    }

    var swiftFunctionName: String {
        for annotation in annotations {
            if case .swiftFunctionName(let name) = annotation {
                return name
            }
        }
        return name.capitalizedFirst
    }

    var threadgroupGeometry: (Int, Int, Int)? {
        for annotation in annotations {
            if case .swiftThreadgroupGeometry(let w, let h, let d) = annotation {
                return (w, h, d)
            }
        }
        return nil
    }
    
    var gridSize: (String, String, String)? {
        for annotation in annotations {
            if case .swiftGridSize(let widthexpr, let heightexpr, let depthexpr) = annotation {
                return (widthexpr, heightexpr, depthexpr)
            }
        }
        return nil
    }
}

extension String {
    var capitalizedFirst: String {
        guard !isEmpty else { return self }
        return prefix(1).uppercased() + dropFirst()
    }
}

enum CodegenError: Error, LocalizedError {
    case fileNotFound(String)
    case invalidFileType(String)
    case bindingMismatch(String, expected: Int, actual: Int)
    case invalidBufferIndices(String, [Int])

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .invalidFileType(let path):
            return "Invalid file type (expected .metal): \(path)"
        case .bindingMismatch(let kernel, let expected, let actual):
            return
                "Kernel '\(kernel)': Expected \(expected) Swift bindings for buffer parameters, got \(actual)"
        case .invalidBufferIndices(let kernel, let indices):
            return
                "Kernel '\(kernel)': Buffer indices should be consecutive starting from 0, got: \(indices)"
        }
    }
}

enum MetalKernelError: Error, LocalizedError {
    case preconditionFailed(String)
    case failedToCreateResources
    case functionNotFound(String)
    case pipelineCreationFailed(String, Error)

    var errorDescription: String? {
        switch self {
        case .preconditionFailed(let message):
            return message
        case .failedToCreateResources:
            return "Failed to create Metal command buffer or encoder"
        case .functionNotFound(let name):
            return "Could not find function '\(name)'"
        case .pipelineCreationFailed(let name, let error):
            return
                "Could not create pipeline for '\(name)': \(error.localizedDescription)"
        }
    }
}
