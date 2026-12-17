import Foundation
import HTTPTypes

public struct KawarimiScenarioStep: Sendable, Equatable {
    public var kawarimiId: String
    public var override: MockOverride
    public var next: String?

    public init(kawarimiId: String, override: MockOverride, next: String? = nil) {
        self.kawarimiId = kawarimiId
        self.override = override
        self.next = next
    }
}

public struct KawarimiScenarioBundle: Sendable, Equatable {
    public var overrides: [MockOverride]
    public var scenarios: [KawarimiScenario]

    public init(overrides: [MockOverride] = [], scenarios: [KawarimiScenario] = []) {
        self.overrides = overrides
        self.scenarios = scenarios
    }

    /// Wires `initial` to the first step and `next` to the following step (`step.next` is ignored). Duplicate `kawarimiId` values are rejected.
    public static func sequence(
        scenarioId: String,
        steps: [KawarimiScenarioStep],
        pathPrefix: String = "",
        description: String? = nil
    ) throws -> KawarimiScenarioBundle {
        let prepared = try prepare(scenarioId: scenarioId, steps: steps, pathPrefix: pathPrefix)
        var seen: Set<String> = []
        for step in prepared.steps where !seen.insert(step.kawarimiId).inserted {
            throw KawarimiScenarioBuilderError.duplicateKawarimiId(
                scenarioId: prepared.scenarioId,
                kawarimiId: step.kawarimiId
            )
        }
        let wired = prepared.steps.enumerated().map { index, step in
            PreparedStep(
                kawarimiId: step.kawarimiId,
                next: index + 1 < prepared.steps.count ? prepared.steps[index + 1].kawarimiId : nil,
                override: step.override
            )
        }
        return try assemble(
            scenarioId: prepared.scenarioId,
            initial: prepared.steps[0].kawarimiId,
            steps: wired,
            description: description
        )
    }

    /// Keeps each step's `next`. The same `kawarimiId` may appear on different endpoints; a repeated `(kawarimiId, method, path)` is rejected.
    public static func build(
        scenarioId: String,
        initial: String,
        steps: [KawarimiScenarioStep],
        pathPrefix: String = "",
        description: String? = nil
    ) throws -> KawarimiScenarioBundle {
        let prepared = try prepare(scenarioId: scenarioId, steps: steps, pathPrefix: pathPrefix)
        guard let initialId = KawarimiScenarioTokens.normalize(initial) else {
            throw KawarimiScenarioBuilderError.invalidInitial(scenarioId: prepared.scenarioId, initial: initial)
        }
        let ids = Set(prepared.steps.map(\.kawarimiId))
        guard ids.contains(initialId) else {
            throw KawarimiScenarioBuilderError.missingInitial(scenarioId: prepared.scenarioId, initial: initialId)
        }

        var wired: [PreparedStep] = []
        wired.reserveCapacity(prepared.steps.count)
        var caseKeys: Set<String> = []
        for step in prepared.steps {
            let nextId: String?
            if let requested = step.requestedNext {
                guard let normalized = KawarimiScenarioTokens.normalize(requested) else {
                    throw KawarimiScenarioBuilderError.invalidNext(
                        scenarioId: prepared.scenarioId,
                        kawarimiId: step.kawarimiId,
                        next: requested
                    )
                }
                guard ids.contains(normalized) else {
                    throw KawarimiScenarioBuilderError.missingNext(
                        scenarioId: prepared.scenarioId,
                        kawarimiId: step.kawarimiId,
                        next: normalized
                    )
                }
                nextId = normalized
            } else {
                nextId = nil
            }
            let method = step.override.method.rawValue.uppercased()
            let caseKey = "\(step.kawarimiId)|\(method)|\(step.override.path)"
            if !caseKeys.insert(caseKey).inserted {
                throw KawarimiScenarioBuilderError.duplicateCase(
                    scenarioId: prepared.scenarioId,
                    kawarimiId: step.kawarimiId,
                    method: method,
                    path: step.override.path
                )
            }
            wired.append(PreparedStep(kawarimiId: step.kawarimiId, next: nextId, override: step.override))
        }
        return try assemble(
            scenarioId: prepared.scenarioId,
            initial: initialId,
            steps: wired,
            description: description
        )
    }

    public static func combine(
        _ bundles: [KawarimiScenarioBundle],
        additionalOverrides: [MockOverride] = []
    ) throws -> KawarimiScenarioBundle {
        var scenarioIds: Set<String> = []
        var scenarios: [KawarimiScenario] = []
        var merged = KawarimiScenarioBundle()
        for bundle in bundles {
            for scenario in bundle.scenarios {
                let scenarioId = KawarimiScenarioTokens.normalize(scenario.scenarioId) ?? scenario.scenarioId
                if !scenarioIds.insert(scenarioId).inserted {
                    throw KawarimiScenarioBuilderError.duplicateScenarioId(scenarioId)
                }
                scenarios.append(scenario)
            }
            for override in bundle.overrides {
                try merged.insert(override)
            }
        }
        for override in additionalOverrides {
            try merged.insert(override)
        }
        merged.scenarios = scenarios
        return merged
    }

    @discardableResult
    public func write(configURL: URL, scenariosURL: URL) throws -> (configWritten: Bool, scenariosWritten: Bool) {
        let configWritten = try KawarimiConfig(overrides: overrides).write(to: configURL)
        let scenariosWritten = try KawarimiScenariosFile(scenarios: scenarios).write(to: scenariosURL)
        return (configWritten, scenariosWritten)
    }

    private mutating func insert(_ override: MockOverride) throws {
        guard let rowId = override.rowId else {
            overrides.append(override)
            return
        }
        if let existing = overrides.first(where: { $0.rowId == rowId }) {
            guard existing == override else {
                throw KawarimiScenarioBuilderError.conflictingRowId(rowId)
            }
            return
        }
        overrides.append(override)
    }
}

public enum KawarimiScenarioBuilderError: Error, Equatable, Sendable, LocalizedError {
    case emptySteps(scenarioId: String)
    case invalidScenarioId(String)
    case invalidKawarimiId(scenarioId: String, kawarimiId: String)
    case invalidInitial(scenarioId: String, initial: String)
    case invalidNext(scenarioId: String, kawarimiId: String, next: String)
    case missingInitial(scenarioId: String, initial: String)
    case missingNext(scenarioId: String, kawarimiId: String, next: String)
    case duplicateKawarimiId(scenarioId: String, kawarimiId: String)
    case duplicateCase(scenarioId: String, kawarimiId: String, method: String, path: String)
    case duplicateScenarioId(String)
    case conflictingRowId(MockOverrideRowID)

    public var errorDescription: String? {
        switch self {
        case .emptySteps(let scenarioId):
            "Scenario '\(scenarioId)' has no steps"
        case .invalidScenarioId(let scenarioId):
            "Invalid scenarioId '\(scenarioId)'"
        case .invalidKawarimiId(let scenarioId, let kawarimiId):
            "Scenario '\(scenarioId)': invalid kawarimiId '\(kawarimiId)'"
        case .invalidInitial(let scenarioId, let initial):
            "Scenario '\(scenarioId)': invalid initial '\(initial)'"
        case .invalidNext(let scenarioId, let kawarimiId, let next):
            "Scenario '\(scenarioId)' case '\(kawarimiId)': invalid next '\(next)'"
        case .missingInitial(let scenarioId, let initial):
            "Scenario '\(scenarioId)': initial '\(initial)' has no matching step"
        case .missingNext(let scenarioId, let kawarimiId, let next):
            "Scenario '\(scenarioId)' case '\(kawarimiId)': next '\(next)' has no matching step"
        case .duplicateKawarimiId(let scenarioId, let kawarimiId):
            "Scenario '\(scenarioId)': duplicate kawarimiId '\(kawarimiId)'"
        case .duplicateCase(let scenarioId, let kawarimiId, let method, let path):
            "Scenario '\(scenarioId)': duplicate case for kawarimiId '\(kawarimiId)' at \(method) \(path)"
        case .duplicateScenarioId(let scenarioId):
            "Duplicate scenarioId '\(scenarioId)'"
        case .conflictingRowId(let rowId):
            "Conflicting overrides for rowId \(rowId.rawValue)"
        }
    }
}

private struct PreparedStep {
    var kawarimiId: String
    var next: String?
    var override: MockOverride
}

private struct PreparedInput {
    var scenarioId: String
    var steps: [PreparedStepInput]
}

private struct PreparedStepInput {
    var kawarimiId: String
    var requestedNext: String?
    var override: MockOverride
}

private func prepare(
    scenarioId rawScenarioId: String,
    steps: [KawarimiScenarioStep],
    pathPrefix: String
) throws -> PreparedInput {
    guard let scenarioId = KawarimiScenarioTokens.normalize(rawScenarioId) else {
        throw KawarimiScenarioBuilderError.invalidScenarioId(rawScenarioId)
    }
    guard !steps.isEmpty else {
        throw KawarimiScenarioBuilderError.emptySteps(scenarioId: scenarioId)
    }
    let preparedSteps = try steps.map { step in
        guard let kawarimiId = KawarimiScenarioTokens.normalize(step.kawarimiId) else {
            throw KawarimiScenarioBuilderError.invalidKawarimiId(scenarioId: scenarioId, kawarimiId: step.kawarimiId)
        }
        return PreparedStepInput(
            kawarimiId: kawarimiId,
            requestedNext: step.next,
            override: normalizedOverride(step.override, pathPrefix: pathPrefix)
        )
    }
    return PreparedInput(scenarioId: scenarioId, steps: preparedSteps)
}

private func assemble(
    scenarioId: String,
    initial: String,
    steps: [PreparedStep],
    description: String? = nil
) throws -> KawarimiScenarioBundle {
    var overrides: [MockOverride] = []
    var cases: [KawarimiScenarioCase] = []
    cases.reserveCapacity(steps.count)
    for step in steps {
        let method = step.override.method.rawValue.uppercased()
        let rowId = step.override.rowId ?? DeterministicScenarioRowID.make(
            scenarioId: scenarioId,
            kawarimiId: step.kawarimiId,
            method: method,
            path: step.override.path
        )
        var override = step.override
        override.rowId = rowId
        if let existing = overrides.first(where: { $0.rowId == rowId }) {
            guard existing == override else {
                throw KawarimiScenarioBuilderError.conflictingRowId(rowId)
            }
        } else {
            overrides.append(override)
        }
        cases.append(
            KawarimiScenarioCase(
                kawarimiId: step.kawarimiId,
                next: step.next,
                rowId: rowId,
                endpoint: KawarimiScenarioEndpoint(method: method, path: override.path)
            )
        )
    }
    return KawarimiScenarioBundle(
        overrides: overrides,
        scenarios: [
            KawarimiScenario(
                scenarioId: scenarioId,
                initial: initial,
                cases: cases,
                description: normalizedDescription(description)
            ),
        ]
    )
}

private func normalizedDescription(_ raw: String?) -> String? {
    guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
        return nil
    }
    return trimmed
}

/// `KawarimiScenarioResolver` requires `override.path` and `endpoint.path` to match exactly.
/// The in-memory store applies `pathPrefix` only to overrides, so the builder applies it to both.
private func normalizedOverride(_ override: MockOverride, pathPrefix: String) -> MockOverride {
    var result = override
    result.path = alignedScenarioPath(override.path, pathPrefix: pathPrefix)
    if let method = HTTPRequest.Method(override.method.rawValue.uppercased()) {
        result.method = method
    }
    return result
}

private func alignedScenarioPath(_ raw: String, pathPrefix: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let pathOnly = KawarimiRequestPath.pathOnly(trimmed)
    return KawarimiPath.aligned(path: pathOnly, pathPrefix: pathPrefix)
}

/// SHA-256 name hash. CryptoKit is unavailable on Linux, and `Swift.Hasher` is seeded per process.
/// Version 5 and the RFC 4122 variant keep the first 16 digest bytes a valid `MockOverrideRowID`.
private enum DeterministicScenarioRowID {
    static func make(scenarioId: String, kawarimiId: String, method: String, path: String) -> MockOverrideRowID {
        let payload = [scenarioId, kawarimiId, method, path].joined(separator: "\u{1e}")
        var bytes = Array(SHA256Digest.hash(Data(payload.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let uuid = "\(slice(hex, 0, 8))-\(slice(hex, 8, 12))-\(slice(hex, 12, 16))-\(slice(hex, 16, 20))-\(slice(hex, 20, 32))"
        guard let rowId = MockOverrideRowID(rawValue: uuid) else {
            preconditionFailure("deterministic scenario rowId was not a UUID: \(uuid)")
        }
        return rowId
    }

    private static func slice(_ hex: String, _ start: Int, _ end: Int) -> String {
        let lower = hex.index(hex.startIndex, offsetBy: start)
        let upper = hex.index(hex.startIndex, offsetBy: end)
        return String(hex[lower..<upper])
    }
}

private enum SHA256Digest {
    static func hash(_ message: Data) -> [UInt8] {
        var state: [UInt32] = [
            0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
            0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
        ]
        var bytes = [UInt8](message)
        let bitLength = UInt64(bytes.count) &* 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 {
            bytes.append(0)
        }
        for shift in stride(from: 56, through: 0, by: -8) {
            bytes.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
        }

        var offset = 0
        while offset < bytes.count {
            var words = [UInt32](repeating: 0, count: 64)
            for index in 0..<16 {
                let start = offset + index * 4
                words[index] = (UInt32(bytes[start]) << 24)
                    | (UInt32(bytes[start + 1]) << 16)
                    | (UInt32(bytes[start + 2]) << 8)
                    | UInt32(bytes[start + 3])
            }
            for index in 16..<64 {
                let s0 = rotr(words[index - 15], 7) ^ rotr(words[index - 15], 18) ^ (words[index - 15] >> 3)
                let s1 = rotr(words[index - 2], 17) ^ rotr(words[index - 2], 19) ^ (words[index - 2] >> 10)
                words[index] = words[index - 16] &+ s0 &+ words[index - 7] &+ s1
            }

            var a = state[0]
            var b = state[1]
            var c = state[2]
            var d = state[3]
            var e = state[4]
            var f = state[5]
            var g = state[6]
            var h = state[7]
            for index in 0..<64 {
                let s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)
                let choice = (e & f) ^ (~e & g)
                let temp1 = h &+ s1 &+ choice &+ roundConstants[index] &+ words[index]
                let s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)
                let majority = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ majority
                h = g
                g = f
                f = e
                e = d &+ temp1
                d = c
                c = b
                b = a
                a = temp1 &+ temp2
            }
            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            state[4] = state[4] &+ e
            state[5] = state[5] &+ f
            state[6] = state[6] &+ g
            state[7] = state[7] &+ h
            offset += 64
        }

        var digest = [UInt8]()
        digest.reserveCapacity(32)
        for word in state {
            digest.append(UInt8((word >> 24) & 0xff))
            digest.append(UInt8((word >> 16) & 0xff))
            digest.append(UInt8((word >> 8) & 0xff))
            digest.append(UInt8(word & 0xff))
        }
        return digest
    }

    private static func rotr(_ value: UInt32, _ count: UInt32) -> UInt32 {
        (value >> count) | (value << (32 - count))
    }

    private static let roundConstants: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]
}
