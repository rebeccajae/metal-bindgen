// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Foundation
import Logging

struct MetalParser {
    private let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    // MARK: - Low-level Parsing Utilities

    internal func splitParameters(_ paramsString: String) -> [String] {
        var components: [String] = []
        var current = ""
        var bracketDepth = 0

        for char in paramsString {
            switch char {
            case "[":
                bracketDepth += 1
                current.append(char)
            case "]":
                bracketDepth -= 1
                current.append(char)
            case "," where bracketDepth == 0:
                components.append(current)
                current = ""
            default:
                current.append(char)
            }
        }

        if !current.isEmpty {
            components.append(current.trimmingCharacters(in: .whitespaces))
        }

        return components
    }

    internal func extractBufferIndex(from attrBindName: String) -> Int? {
        guard attrBindName.hasPrefix("buffer(") && attrBindName.hasSuffix(")")
        else {
            return nil
        }

        let bufferIndexString = String(
            attrBindName.dropFirst("buffer(".count).dropLast()
        )
        guard let bufferIndex = Int(bufferIndexString) else {
            logger.debug("could not parse buffer index: '\(bufferIndexString)'")
            return nil
        }

        return bufferIndex
    }

    internal func findParameterBounds(in line: String) -> (
        String.Index, String.Index
    )? {
        guard let openParenIndex = line.firstIndex(of: "(") else {
            logger.debug("no opening parenthesis found")
            return nil
        }

        // Find matching closing parenthesis
        var parenCount = 0
        var closeParenIndex: String.Index?

        for index in line.indices[openParenIndex...] {
            let char = line[index]
            switch char {
            case "(":
                parenCount += 1
            case ")":
                parenCount -= 1
                if parenCount == 0 {
                    closeParenIndex = index
                    break
                }
            default:
                break
            }
        }

        guard let closeIndex = closeParenIndex else {
            logger.debug("no matching closing parenthesis found")
            return nil
        }

        let paramStartIndex = line.index(after: openParenIndex)
        return (paramStartIndex, closeIndex)
    }

    // MARK: - Annotation Parsing

    internal func parseBindingArgs(_ args: String) -> [(String, String)] {
        logger.debug("parsing binding args: '\(args)'")

        let result = args.components(separatedBy: ",").compactMap {
            component -> (String, String)? in
            let trimmed = component.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.components(separatedBy: ":")

            guard parts.count == 2 else {
                logger.debug("invalid binding part: '\(trimmed)'")
                return nil
            }

            let name = parts[0].trimmingCharacters(in: .whitespaces)
            let type = parts[1].trimmingCharacters(in: .whitespaces)
            logger.debug("found binding: '\(name)' -> '\(type)'")
            return (name, type)
        }

        logger.debug("total bindings found: \(result.count)")
        return result
    }

    internal func parseBindValueArgs(_ args: String) -> KernelAnnotation? {
        let components = args.components(separatedBy: ",")
        guard components.count == 2 else { return nil }

        let paramDef = components[0].trimmingCharacters(in: .whitespaces)
        let valueExpr = components[1].trimmingCharacters(in: .whitespaces)
        let paramParts = paramDef.components(separatedBy: ":")

        guard paramParts.count == 2 else { return nil }

        let paramName = paramParts[0].trimmingCharacters(in: .whitespaces)
        let paramType = paramParts[1].trimmingCharacters(in: .whitespaces)

        return .swiftBindValue(paramName, paramType, valueExpr)
    }

    internal func parseEnsureArgs(_ args: String) -> KernelAnnotation? {
        let components = args.components(separatedBy: ",")
        let condition = components[0].trimmingCharacters(in: .whitespaces)
        let message =
            components.count > 1
            ? components[1].trimmingCharacters(in: .whitespaces) : nil
        return .swiftEnsure(condition, message)
    }

    internal func parseThreadgroupGeometryArgs(_ args: String)
        -> KernelAnnotation?
    {
        let cleanArgs = args.replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let components = cleanArgs.components(separatedBy: ",")

        guard components.count == 3,
            let width = Int(components[0].trimmingCharacters(in: .whitespaces)),
            let height = Int(
                components[1].trimmingCharacters(in: .whitespaces)
            ),
            let depth = Int(components[2].trimmingCharacters(in: .whitespaces))
        else {
            return nil
        }

        return .swiftThreadgroupGeometry(width, height, depth)
    }
    
    internal func parseGridSizeArgs(_ args: String)
        -> KernelAnnotation?
    {
        let cleanArgs = args.replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let components = cleanArgs.components(separatedBy: ",")

        guard components.count == 3 else {
            return nil
        }
        
        let widthexpr = components[0].trimmingCharacters(in: .whitespaces)
        let heightexpr = components[1].trimmingCharacters(in: .whitespaces)
        let depthexpr = components[2].trimmingCharacters(in: .whitespaces)

        return .swiftGridSize(widthexpr, heightexpr, depthexpr)
    }

    internal func parseAnnotation(_ line: String) -> KernelAnnotation? {
        let pattern = #"//\s*@(\w+)\((.*?)\)"#

        guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(
                in: line,
                range: NSRange(line.startIndex..., in: line)
            ),
            let typeRange = Range(match.range(at: 1), in: line),
            let argsRange = Range(match.range(at: 2), in: line)
        else {
            return nil
        }

        let annotationType = String(line[typeRange])
        let args = String(line[argsRange])

        switch annotationType {
        case "swift_binding":
            return .swiftBinding(parseBindingArgs(args))
        case "swift_bind_value":
            return parseBindValueArgs(args)
        case "swift_ensure":
            return parseEnsureArgs(args)
        case "swift_threadgroup_geometry":
            return parseThreadgroupGeometryArgs(args)
        case "swift_function_name":
            return .swiftFunctionName(args.trimmingCharacters(in: .whitespaces))
        case "swift_grid_size":
            return parseGridSizeArgs(args)
        default:
            return .unknown(annotationType, args)
        }
    }

    // MARK: - Parameter Parsing

    internal func parseKernelParameter(_ paramString: String)
        -> KernelParameter?
    {
        logger.debug("trying to parse parameter: '\(paramString)'")

        let trimmed = paramString.trimmingCharacters(in: .whitespaces)

        guard let attrStart = trimmed.range(of: "[["),
            let attrEnd = trimmed.range(
                of: "]]",
                range: attrStart.upperBound..<trimmed.endIndex
            )
        else {
            logger.debug("could not find attribute bounds")
            return nil
        }

        let attrBindName = String(
            trimmed[attrStart.upperBound..<attrEnd.lowerBound]
        )
        let bufferIndex = extractBufferIndex(from: attrBindName)

        let beforeAttr = String(trimmed[..<attrStart.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let components = beforeAttr.components(
            separatedBy: .whitespacesAndNewlines
        ).filter { !$0.isEmpty }

        guard let paramName = components.last, components.count >= 2 else {
            logger.debug(
                "could not extract parameter name from: '\(beforeAttr)'"
            )
            return nil
        }

        let typeComponents = components.dropLast()
        let fullType = typeComponents.joined(separator: " ")

        logger.debug(
            "successfully parsed parameter - name: '\(paramName)', type: '\(fullType)', index: '\(bufferIndex?.description ?? "nil")'"
        )

        return KernelParameter(
            name: paramName,
            type: fullType,
            bufferIndex: bufferIndex,
            bindpoint: attrBindName
        )
    }

    internal func parseKernelParameters(_ paramsString: String)
        -> [KernelParameter]
    {
        logger.debug("parsing parameters from: '\(paramsString)'")

        let components = splitParameters(paramsString)
        logger.debug("split into \(components.count) components:")

        for (index, component) in components.enumerated() {
            logger.debug(
                "  [\(index)]: '\(component.trimmingCharacters(in: .whitespaces))'"
            )
        }

        return components.compactMap { component in
            let trimmed = component.trimmingCharacters(in: .whitespaces)
            guard let param = parseKernelParameter(trimmed) else {
                logger.debug("failed to parse parameter: '\(trimmed)'")
                return nil
            }
            logger.debug("successfully parsed parameter: \(param.name)")
            return param
        }
    }

    // MARK: - Kernel Signature Parsing

    internal func parseKernelSignature(from line: String) -> KernelDefinition? {
        // Extract kernel name
        let namePattern = #"kernel\s+\w+\s+(\w+)\s*\("#

        guard let nameRegex = try? NSRegularExpression(pattern: namePattern),
            let nameMatch = nameRegex.firstMatch(
                in: line,
                range: NSRange(line.startIndex..., in: line)
            ),
            let nameRange = Range(nameMatch.range(at: 1), in: line)
        else {
            logger.debug("failed to extract kernel name")
            return nil
        }

        let kernelName = String(line[nameRange])
        logger.debug("extracted kernel name: '\(kernelName)'")

        // Extract parameters
        guard
            let (paramStartIndex, paramEndIndex) = findParameterBounds(in: line)
        else {
            logger.debug("failed to find parameter bounds")
            return nil
        }

        let paramsString = String(line[paramStartIndex..<paramEndIndex])
        logger.debug("extracted params string: '\(paramsString)'")

        let parameters = parseKernelParameters(paramsString)
        return KernelDefinition(
            name: kernelName,
            parameters: parameters,
            annotations: []
        )
    }

    private func parseKernelSignature(
        from lines: [String],
        startingAt startIndex: Int
    ) -> (KernelDefinition?, Int) {
        var combinedSignature = ""
        var linesConsumed = 0
        var braceCount = 0
        var parenCount = 0

        for lineIndex in startIndex..<lines.count {
            let line = lines[lineIndex].trimmingCharacters(in: .whitespaces)
            combinedSignature += line + " "
            linesConsumed += 1

            // Count parentheses to know when signature is complete
            for char in line {
                switch char {
                case "(":
                    parenCount += 1
                case ")":
                    parenCount -= 1
                case "{":
                    braceCount += 1
                    break  // We've reached the function body
                default:
                    break
                }
            }

            // If we've closed all parentheses and found an opening brace, we're done
            if parenCount == 0 && (braceCount > 0 || line.hasSuffix(")")) {
                break
            }
        }

        logger.debug("combined signature: '\(combinedSignature)'")

        guard let kernel = parseKernelSignature(from: combinedSignature) else {
            return (nil, linesConsumed)
        }

        return (kernel, linesConsumed)
    }

    // MARK: - Main Parsing Entry Point

    func parseKernels(from content: String) throws -> [KernelDefinition] {
        let lines = content.components(separatedBy: .newlines)
        var kernels: [KernelDefinition] = []
        var currentAnnotations: [KernelAnnotation] = []
        var lineIndex = 0

        while lineIndex < lines.count {
            let line = lines[lineIndex].trimmingCharacters(in: .whitespaces)

            // Check for annotation
            if let annotation = parseAnnotation(line) {
                currentAnnotations.append(annotation)
                lineIndex += 1
                continue
            }

            // Check for kernel definition (might span multiple lines)
            if line.hasPrefix("kernel ") {
                let (kernel, linesConsumed) = parseKernelSignature(
                    from: lines,
                    startingAt: lineIndex
                )
                if let kernel = kernel {
                    let kernelDef = KernelDefinition(
                        name: kernel.name,
                        parameters: kernel.parameters,
                        annotations: currentAnnotations
                    )
                    kernels.append(kernelDef)
                    currentAnnotations.removeAll()
                    lineIndex += linesConsumed
                } else {
                    lineIndex += 1
                }
            } else {
                lineIndex += 1
            }
        }

        return kernels
    }
}
