import Foundation
import HTTPTypes
import Testing

@testable import KawarimiCore

@Suite("KawarimiMockRequestResolver")
struct KawarimiMockRequestResolverTests {
    @Test func scenarioFallbackStillReturnsReasonWhenOverrideMatches() {
        let override = MockOverride(
            path: "/api/greet",
            method: .get,
            statusCode: 201,
            body: "{\"fallback\":true}",
            contentType: "application/json"
        )
        let resolution = KawarimiMockRequestResolver.resolve(
            scenarios: [],
            overrides: [override],
            responseMap: [:],
            requestPath: "/api/greet",
            method: .get,
            operationID: "getGreeting",
            pathPrefix: "/api",
            scenarioIdHeaderRaw: "missing-scenario",
            kawarimiIdHeaderRaw: nil,
            exampleIdHeaderRaw: nil
        )

        #expect(resolution.scenarioFallbackReason == .scenarioNotFound)
        guard case .override(let response, let delayMs, let failureMode, let matchCount) = resolution.outcome else {
            Issue.record("Expected override outcome, got \(resolution.outcome)")
            return
        }
        #expect(response.statusCode == 201)
        #expect(response.body == "{\"fallback\":true}")
        #expect(delayMs == nil)
        #expect(failureMode == nil)
        #expect(matchCount == 1)
    }

    @Test func multipleMatchingOverridesReportMatchCount() {
        let first = MockOverride(
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            body: "{\"n\":1}",
            contentType: "application/json"
        )
        let second = MockOverride(
            path: "/api/greet",
            method: .get,
            statusCode: 202,
            body: "{\"n\":2}",
            contentType: "application/json"
        )
        let resolution = KawarimiMockRequestResolver.resolve(
            scenarios: [],
            overrides: [first, second],
            responseMap: [:],
            requestPath: "/api/greet",
            method: .get,
            operationID: "getGreeting",
            pathPrefix: "/api",
            scenarioIdHeaderRaw: nil,
            kawarimiIdHeaderRaw: nil,
            exampleIdHeaderRaw: nil
        )

        #expect(resolution.scenarioFallbackReason == nil)
        guard case .override(let response, _, _, let matchCount) = resolution.outcome else {
            Issue.record("Expected override outcome, got \(resolution.outcome)")
            return
        }
        #expect(response.statusCode == 200)
        #expect(matchCount == 2)
    }

    @Test func scenarioMatchReturnsNextIdAndNoFallbackReason() {
        let rowId = MockOverrideRowID(rawValue: UUID().uuidString.lowercased())!
        let override = MockOverride(
            rowId: rowId,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            isEnabled: false,
            body: "{\"step\":1}",
            contentType: "application/json"
        )
        let scenario = KawarimiScenario(
            scenarioId: "flow",
            initial: "a",
            cases: [
                KawarimiScenarioCase(
                    kawarimiId: "a",
                    next: "b",
                    rowId: rowId,
                    endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
                ),
            ]
        )

        let resolution = KawarimiMockRequestResolver.resolve(
            scenarios: [scenario],
            overrides: [override],
            responseMap: [:],
            requestPath: "/api/greet",
            method: .get,
            operationID: "getGreeting",
            pathPrefix: "/api",
            scenarioIdHeaderRaw: "flow",
            kawarimiIdHeaderRaw: nil,
            exampleIdHeaderRaw: nil
        )

        #expect(resolution.scenarioFallbackReason == nil)
        guard case .scenario(let response, let nextId, _, _) = resolution.outcome else {
            Issue.record("Expected scenario outcome, got \(resolution.outcome)")
            return
        }
        #expect(response.body == "{\"step\":1}")
        #expect(nextId == "b")
    }

    @Test func missPreservesScenarioFallbackReason() {
        let resolution = KawarimiMockRequestResolver.resolve(
            scenarios: [],
            overrides: [],
            responseMap: [:],
            requestPath: "/api/greet",
            method: .get,
            operationID: "getGreeting",
            pathPrefix: "/api",
            scenarioIdHeaderRaw: "unknown",
            kawarimiIdHeaderRaw: nil,
            exampleIdHeaderRaw: nil
        )

        #expect(resolution.outcome == .miss)
        #expect(resolution.scenarioFallbackReason == .scenarioNotFound)
    }

    @Test func serverRequestPathJoinsBaseAndRelativePath() {
        #expect(KawarimiRequestPath.serverRequestPath(baseURL: URL(string: "https://h/api")!, requestPath: "/greet") == "/api/greet")
        #expect(KawarimiRequestPath.serverRequestPath(baseURL: URL(string: "https://h/api/")!, requestPath: "/greet") == "/api/greet")
        #expect(KawarimiRequestPath.serverRequestPath(baseURL: URL(string: "https://h")!, requestPath: "/greet?q=1") == "/greet")
        #expect(KawarimiRequestPath.serverRequestPath(baseURL: URL(string: "https://h/api")!, requestPath: nil) == "/api")
    }
}
