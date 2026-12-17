import Foundation
import HTTPTypes

public enum KawarimiScenarioDefaults {
    public static let fileName = "kawarimi-scenarios.json"
    public static let environmentKey = "KAWARIMI_SCENARIOS_CONFIG"

    /// Resolution order: `explicit` → ``environmentKey`` → `{config directory}/``fileName````.
    public static func resolvedPath(
        explicit: String? = nil,
        configAbsolutePath: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        if let explicit {
            let trimmed = explicit.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        if let env = environment[environmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !env.isEmpty {
            return env
        }
        let baseDir = (configAbsolutePath as NSString).deletingLastPathComponent
        return (baseDir as NSString).appendingPathComponent(fileName)
    }

    /// `true` when the path came from CLI `--scenarios` or ``environmentKey`` (not the default beside config).
    public static func pathIsExplicit(
        cliExplicit: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if let cliExplicit {
            let trimmed = cliExplicit.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return true
            }
        }
        if let env = environment[environmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !env.isEmpty {
            return true
        }
        return false
    }
}

public struct KawarimiScenariosFile: Codable, Sendable, Equatable {
    public var scenarios: [KawarimiScenario]

    public init(scenarios: [KawarimiScenario] = []) {
        self.scenarios = scenarios
    }

    public func encodedJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    @discardableResult
    public func write(to url: URL) throws -> Bool {
        let data = try encodedJSONData()
        if let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64).flatMap({ Int(exactly: $0) }),
           size == data.count,
           let existing = try? Data(contentsOf: url),
           existing == data {
            return false
        }
        try data.write(to: url, options: .atomic)
        return true
    }
}

public struct KawarimiScenario: Codable, Sendable, Equatable {
    public var scenarioId: String
    public var initial: String
    public var cases: [KawarimiScenarioCase]
    public var description: String?

    public init(
        scenarioId: String,
        initial: String,
        cases: [KawarimiScenarioCase] = [],
        description: String? = nil
    ) {
        self.scenarioId = scenarioId
        self.initial = initial
        self.cases = cases
        self.description = description
    }
}

public struct KawarimiScenarioCase: Codable, Sendable, Equatable {
    public var kawarimiId: String
    public var next: String?
    public var rowId: MockOverrideRowID
    public var endpoint: KawarimiScenarioEndpoint

    public init(
        kawarimiId: String,
        next: String? = nil,
        rowId: MockOverrideRowID,
        endpoint: KawarimiScenarioEndpoint
    ) {
        self.kawarimiId = kawarimiId
        self.next = next
        self.rowId = rowId
        self.endpoint = endpoint
    }
}

public struct KawarimiScenarioEndpoint: Codable, Sendable, Equatable {
    public var method: String
    public var path: String

    public init(method: String, path: String) {
        self.method = method
        self.path = path
    }

    public init(method: HTTPRequest.Method, path: String) {
        self.method = method.rawValue.uppercased()
        self.path = path
    }

    public func normalizedMethod() -> HTTPRequest.Method? {
        HTTPRequest.Method(method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }

    public func normalizedPath() -> String {
        KawarimiRequestPath.pathOnly(path)
    }
}
