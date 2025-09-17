// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import Foundation
import Logging

struct MetalBindgen {
    let logger: Logger
    let parser: MetalParser
    let generator: KernelGenerator

    init(logger: Logger) {
        self.logger = logger
        self.parser = MetalParser(logger: logger)
        self.generator = KernelGenerator(logger: logger)
    }

    func processInput(_ path: String) throws -> [URL: String] {
        let url = URL(fileURLWithPath: path)
        var isDirectory: ObjCBool = false

        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw CodegenError.fileNotFound(path)
        }

        if isDirectory.boolValue {
            return try processDirectory(url)
        } else if path.hasSuffix(".metal") {
            return [url: try processFile(url)]
        } else {
            throw CodegenError.invalidFileType(path)
        }
    }

    private func processDirectory(_ url: URL) throws -> [URL: String] {
        let files = try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil)
        let metalFiles = files.filter { $0.pathExtension == "metal" }

        var mapping = [URL: String]()
        self.logger.debug("Found \(metalFiles.count) .metal files in \(url.absoluteString)")
        for file in metalFiles {
            self.logger.debug("Processing \(file.lastPathComponent)")
            mapping[file] = try processFile(file)
        }
        return mapping
    }

    private func processFile(_ url: URL) throws -> String {
        let content = try String(contentsOf: url, encoding: .utf8)
        let kernels = try parser.parseKernels(from: content)
        let className = url.deletingPathExtension().lastPathComponent
        return try generator.generateSwiftClass(kernels, className: className.capitalizedFirst)
    }
}
