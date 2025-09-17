// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import ArgumentParser
import Foundation
import Logging

struct MetalCodegen: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Generate Swift bindings for Metal kernels"
    )
    
    @Argument(help: "Path to .metal file or directory containing .metal files")
    var inputPath: String
    
    @Option(name: .shortAndLong, help: "Output directory for generated .swift files (optional)")
    var output: String?
    
    @Flag(name: .long, help: "Enable debug output")
    var debug: Bool = false
    
    func run() throws {
        var logger = Logger(label: "com.rebeccajae.MetalBindgen")
        if debug {
            logger.logLevel = .debug
        }
        
        let bindgen = MetalBindgen(logger: logger)
        let results = try bindgen.processInput(inputPath)
        
        if let outputDir = output {
            try writeSwiftFiles(results: results, outputDirectory: outputDir, logger: logger)
        } else {
            for result in results {
                print(result.value)
            }
        }
    }
    
    private func writeSwiftFiles(results: [URL: String], outputDirectory: String, logger: Logger) throws {
        let outputURL = URL(fileURLWithPath: outputDirectory)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true, attributes: nil)
        
        for (sourceURL, swiftCode) in results {
            let sourceFilename = sourceURL.deletingPathExtension().lastPathComponent
            let outputFilename = "\(sourceFilename).swift"
            let outputFileURL = outputURL.appendingPathComponent(outputFilename)
            logger.debug("Writing Swift bindings for \(sourceURL.path) to \(outputFileURL.path)")
            try swiftCode.write(to: outputFileURL, atomically: true, encoding: .utf8)
            logger.info("Generated: \(outputFileURL.path)")
        }
        logger.info("Generated \(results.count) Swift binding file(s) in \(outputDirectory)")
    }
}

MetalCodegen.main()
