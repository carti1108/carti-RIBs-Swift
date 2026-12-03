import BridgeGenCore
import Foundation

struct Options {
    var coreDirs: [String] = []
    var featuresDir: String = ""
    var modulePrefix: String = "Feature"
    var extraImports: [String] = []
    var swiftOut: String?
    /// 셸 기능 기록기(#53, ADR-0044). 테스트 지원 타깃에 둔다.
    var swiftTestingOut: String?
    var tsOut: String?
    var kotlinOut: String?
    var kotlinPackage: String?
    var schemaOut: String?
    /// Swift 소스 대신 읽을 스키마 JSON(#51). 주면 TS·Kotlin·스키마 출력만 만든다.
    var schemaIn: String?
    /// 사용자 타입의 wire 형태와 언어별 변환(#43). 형식은 `TypeMap.parse` 참고.
    var typeMap: String?
    var checkOnly: Bool = false
}

func parseOptions(_ args: [String]) -> Options? {
    var options = Options()
    var i = 1
    while i < args.count {
        let arg = args[i]
        if arg == "--check" {
            options.checkOnly = true
            i += 1
            continue
        }
        guard i + 1 < args.count else { return nil }
        let value = args[i + 1]
        switch arg {
        case "--core-dir": options.coreDirs.append(value)
        case "--features-dir": options.featuresDir = value
        case "--module-prefix": options.modulePrefix = value
        case "--extra-import": options.extraImports.append(value)
        case "--swift-out": options.swiftOut = value
        case "--swift-testing-out": options.swiftTestingOut = value
        case "--ts-out": options.tsOut = value
        case "--kotlin-out": options.kotlinOut = value
        case "--kotlin-package": options.kotlinPackage = value
        case "--schema-out": options.schemaOut = value
        case "--schema-in": options.schemaIn = value
        case "--type-map": options.typeMap = value
        default: return nil
        }
        i += 2
    }
    if options.schemaIn != nil {
        // 스키마에는 Swift 타입이 없어 Swift 코덱과 기록기를 만들 수 없다.
        guard options.featuresDir.isEmpty, options.coreDirs.isEmpty, options.swiftOut == nil, options.swiftTestingOut == nil else { return nil }
    } else {
        guard !options.featuresDir.isEmpty else { return nil }
    }
    if options.kotlinOut != nil && options.kotlinPackage == nil { return nil }
    return options
}

func collectSwiftFiles(under directory: String) -> [URL] {
    let fm = FileManager.default
    let rootURL = URL(fileURLWithPath: directory)
    guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: nil) else { return [] }
    var urls: [URL] = []
    for case let url as URL in enumerator {
        if url.pathExtension == "swift" {
            urls.append(url)
        }
    }
    return urls.sorted { $0.path < $1.path }
}

func emitOrCheck(path: String, content: String, checkOnly: Bool) throws -> Bool {
    let url = URL(fileURLWithPath: path)
    let fm = FileManager.default
    if checkOnly {
        guard fm.fileExists(atPath: url.path) else {
            FileHandle.standardError.write(Data(("missing generated file: \(url.path)\n").utf8))
            return false
        }
        let existing = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "\r\n", with: "\n")
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
        if existing != normalized {
            FileHandle.standardError.write(Data(("out-of-date generated file: \(url.path)\n").utf8))
            return false
        }
        return true
    } else {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
        print("Generated \(url.path)")
        return true
    }
}

func run() throws -> Int32 {
    guard let options = parseOptions(CommandLine.arguments) else {
        let usage = """
        Usage: bridge-gen --features-dir <dir> [--core-dir <dir> ...]
          [--module-prefix <prefix>] [--extra-import <module> ...]
          [--swift-out <file>] [--swift-testing-out <file>] [--ts-out <file>]
          [--kotlin-out <file> --kotlin-package <pkg>] [--schema-out <file>] [--type-map <json>] [--check]
               bridge-gen --schema-in <json> [--ts-out <file>]
          [--kotlin-out <file> --kotlin-package <pkg>] [--schema-out <file>] [--type-map <json>] [--check]
        """
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        return 2
    }

    var typeMap: [String: TypeMapping] = [:]
    if let path = options.typeMap {
        typeMap = try TypeMap.parse(try String(contentsOfFile: path, encoding: .utf8))
    }
    let schema: BridgeSchema
    if let schemaIn = options.schemaIn {
        schema = try SchemaInput.read(try String(contentsOfFile: schemaIn, encoding: .utf8), typeMap: typeMap)
    } else {
        schema = try parseSwiftContract(options: options, typeMap: typeMap)
    }
    return try emit(schema: schema, options: options) ? 0 : 1
}

func parseSwiftContract(options: Options, typeMap: [String: TypeMapping]) throws -> BridgeSchema {
    let fm = FileManager.default
    var modelSources: [String] = []
    for coreDir in options.coreDirs {
        for url in collectSwiftFiles(under: coreDir) {
            modelSources.append(try String(contentsOf: url, encoding: .utf8))
        }
    }

    let featuresURL = URL(fileURLWithPath: options.featuresDir)
    let featureDirs = try fm.contentsOfDirectory(at: featuresURL, includingPropertiesForKeys: [.isDirectoryKey])
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

    var featureInputs: [FeatureInput] = []
    for dir in featureDirs {
        let featureName = dir.lastPathComponent
        let interfaceFile = dir.appendingPathComponent("Interface/\(featureName)Interface.swift")
        guard fm.fileExists(atPath: interfaceFile.path) else { continue }
        let source = try String(contentsOf: interfaceFile, encoding: .utf8)
        featureInputs.append(FeatureInput(
            featureName: featureName,
            interfaceModule: "\(options.modulePrefix)\(featureName)Interface",
            interfaceSource: source
        ))
    }

    return try ContractParser.parseSchema(
        features: featureInputs,
        modelSources: modelSources,
        extraImports: options.extraImports,
        typeMap: typeMap
    )
}

func emit(schema: BridgeSchema, options: Options) throws -> Bool {
    var allOk = true
    if let schemaOut = options.schemaOut {
        let content = SchemaJSONGenerator.generate(schema: schema)
        if try !emitOrCheck(path: schemaOut, content: content, checkOnly: options.checkOnly) {
            allOk = false
        }
    }
    if let swiftOut = options.swiftOut {
        let content = SwiftChannelGenerator.generate(schema: schema)
        if try !emitOrCheck(path: swiftOut, content: content, checkOnly: options.checkOnly) {
            allOk = false
        }
    }
    if let swiftTestingOut = options.swiftTestingOut {
        let content = SwiftRecorderGenerator.generate(schema: schema)
        if try !emitOrCheck(path: swiftTestingOut, content: content, checkOnly: options.checkOnly) {
            allOk = false
        }
    }
    if let tsOut = options.tsOut {
        let content = TypeScriptGenerator.generate(schema: schema)
        if try !emitOrCheck(path: tsOut, content: content, checkOnly: options.checkOnly) {
            allOk = false
        }
    }
    if let kotlinOut = options.kotlinOut, let pkg = options.kotlinPackage {
        let content = KotlinGenerator.generate(schema: schema, packageName: pkg)
        if try !emitOrCheck(path: kotlinOut, content: content, checkOnly: options.checkOnly) {
            allOk = false
        }
    }

    return allOk
}

do {
    exit(try run())
} catch {
    FileHandle.standardError.write(Data(("bridge-gen error: \(error)\n").utf8))
    exit(1)
}
