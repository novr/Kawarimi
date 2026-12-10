import Foundation
import HTTPTypes
import KawarimiCore
import OpenAPIRuntime
import Testing

@testable import KawarimiClient

private final class NextCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [HTTPRequest] = []
    private var bodies: [String?] = []

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return requests.count
    }

    var lastRequest: HTTPRequest? {
        lock.lock()
        defer { lock.unlock() }
        return requests.last
    }

    var lastBody: String? {
        lock.lock()
        defer { lock.unlock() }
        return bodies.last ?? nil
    }

    func record(request: HTTPRequest, bodyText: String?) {
        lock.lock()
        requests.append(request)
        bodies.append(bodyText)
        lock.unlock()
    }
}

private let baseURL = URL(string: "https://example.com/api")!

private func makeStore(
    overrides: [MockOverride] = [],
    scenarios: [KawarimiScenario]? = nil
) async throws -> (KawarimiConfigStore, URL) {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let configPath = dir.appendingPathComponent("kawarimi.json").path
    let scenarioPath = dir.appendingPathComponent("kawarimi-scenarios.json").path
    try JSONEncoder().encode(KawarimiConfig(overrides: overrides))
        .write(to: URL(fileURLWithPath: configPath), options: .atomic)
    if let scenarios {
        try JSONEncoder().encode(KawarimiScenariosFile(scenarios: scenarios))
            .write(to: URL(fileURLWithPath: scenarioPath), options: .atomic)
    }
    let store = try KawarimiConfigStore(configPath: configPath, pathPrefix: "/api", scenariosPath: scenarioPath)
    return (store, dir)
}

private func collect(_ body: HTTPBody?) async throws -> String? {
    guard let body else { return nil }
    return try await String(collecting: body, upTo: 1024 * 1024)
}

@Suite("KawarimiOverrideMiddleware", .timeLimit(.minutes(1)))
struct KawarimiOverrideMiddlewareTests {
    @Test func matchedOverrideReturnsSyntheticResponseWithoutCallingNext() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/greet",
                method: .get,
                statusCode: 201,
                body: "{\"mocked\":true}",
                contentType: "application/json"
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: [:])
        let capture = NextCapture()

        let (response, body) = try await middleware.intercept(
            HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/greet?lang=ja"),
            body: nil,
            baseURL: baseURL,
            operationID: "getGreeting"
        ) { req, reqBody, _ in
            capture.record(request: req, bodyText: try await collect(reqBody))
            return (HTTPResponse(status: .ok), nil)
        }

        #expect(capture.callCount == 0)
        #expect(response.status.code == 201)
        #expect(response.headerFields[.contentType] == "application/json")
        #expect(try await collect(body) == "{\"mocked\":true}")
    }

    @Test func unmatchedRequestCallsNextWithControlHeadersStrippedAndBodyIntact() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/greet",
                method: .post,
                statusCode: 500,
                isEnabled: false,
                body: "{\"disabled\":true}",
                contentType: "application/json"
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: [:])
        let capture = NextCapture()

        var request = HTTPRequest(method: .post, scheme: nil, authority: nil, path: "/greet")
        request.headerFields[.authorization] = "Bearer secret"
        request.headerFields[.contentType] = "application/json"
        request.headerFields[.contentLength] = "12"
        request.headerFields[HTTPField.Name(KawarimiScenarioHeaders.scenarioId)!] = "flow"
        request.headerFields[HTTPField.Name(KawarimiScenarioHeaders.kawarimiId)!] = "step1"
        request.headerFields[HTTPField.Name(KawarimiScenarioHeaders.nextKawarimiId)!] = "step2"
        request.headerFields[HTTPField.Name(KawarimiMockRequestHeaders.exampleId)!] = "alt"
        request.headerFields[HTTPField.Name("x-kawarimi-custom")!] = "drop-me"

        let (response, responseBody) = try await middleware.intercept(
            request,
            body: HTTPBody("{\"hi\":\"ok\"}"),
            baseURL: baseURL,
            operationID: "postGreeting"
        ) { req, reqBody, _ in
            capture.record(request: req, bodyText: try await collect(reqBody))
            var upstream = HTTPResponse(status: .accepted)
            upstream.headerFields[HTTPField.Name("X-Upstream")!] = "live"
            return (upstream, HTTPBody("{\"live\":true}"))
        }

        #expect(capture.callCount == 1)
        #expect(capture.lastBody == "{\"hi\":\"ok\"}")
        let forwarded = try #require(capture.lastRequest)
        #expect(forwarded.headerFields[.authorization] == "Bearer secret")
        #expect(forwarded.headerFields[.contentType] == "application/json")
        #expect(forwarded.headerFields[.contentLength] == "12")
        #expect(forwarded.headerFields[HTTPField.Name(KawarimiScenarioHeaders.scenarioId)!] == nil)
        #expect(forwarded.headerFields[HTTPField.Name(KawarimiScenarioHeaders.kawarimiId)!] == nil)
        #expect(forwarded.headerFields[HTTPField.Name(KawarimiScenarioHeaders.nextKawarimiId)!] == nil)
        #expect(forwarded.headerFields[HTTPField.Name(KawarimiMockRequestHeaders.exampleId)!] == nil)
        #expect(forwarded.headerFields[HTTPField.Name("x-kawarimi-custom")!] == nil)
        #expect(response.status == .accepted)
        #expect(response.headerFields[HTTPField.Name("X-Upstream")!] == "live")
        #expect(try await collect(responseBody) == "{\"live\":true}")
    }

    @Test func orchestrationAdvancesOnSyntheticStepAndResetsOnNextFallthrough() async throws {
        let step1RowId = MockOverrideRowID(rawValue: UUID().uuidString.lowercased())!
        let step1 = MockOverride(
            rowId: step1RowId,
            path: "/api/step1",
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
                    rowId: step1RowId,
                    endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/step1")
                ),
            ]
        )
        let (store, dir) = try await makeStore(overrides: [step1], scenarios: [scenario])
        defer { try? FileManager.default.removeItem(at: dir) }

        let orchestration = KawarimiClientOrchestrationMiddleware(scenarioIdProvider: { _ in "flow" })
        let overrideMiddleware = KawarimiOverrideMiddleware(store: store, responseMap: [:])
        let capture = NextCapture()

        let send: @Sendable (HTTPRequest, String) async throws -> (HTTPResponse, HTTPBody?) = { req, op in
            try await orchestration.intercept(req, body: nil, baseURL: baseURL, operationID: op) { r, b, u in
                try await overrideMiddleware.intercept(r, body: b, baseURL: u, operationID: op) { nr, nb, _ in
                    capture.record(request: nr, bodyText: try await collect(nb))
                    return (HTTPResponse(status: .ok), HTTPBody("{\"live\":true}"))
                }
            }
        }

        let (r1, b1) = try await send(HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/step1"), "getStep1")
        #expect(capture.callCount == 0)
        #expect(r1.status == .ok)
        #expect(try await collect(b1) == "{\"step\":1}")

        // Unmatched step falls through to next; control headers are stripped and orchestration resets state.
        let (r2, b2) = try await send(HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/step2"), "getStep2")
        #expect(capture.callCount == 1)
        #expect(r2.status == .ok)
        #expect(try await collect(b2) == "{\"live\":true}")
        #expect(capture.lastRequest?.headerFields[HTTPField.Name(KawarimiScenarioHeaders.scenarioId)!] == nil)
        #expect(capture.lastRequest?.headerFields[HTTPField.Name(KawarimiScenarioHeaders.kawarimiId)!] == nil)

        // Next call starts from initial ("a") again because state was reset.
        let (_, b3) = try await send(HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/step1"), "getStep1")
        #expect(capture.callCount == 1)
        #expect(try await collect(b3) == "{\"step\":1}")
    }

    @Test func failureModeThrowsWithoutCallingNext() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/fail",
                method: .get,
                statusCode: 200,
                body: "{}",
                contentType: "application/json",
                failureMode: .connectionClose
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: [:])
        let capture = NextCapture()

        await #expect(throws: KawarimiMockFailureError.connectionClose) {
            _ = try await middleware.intercept(
                HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/fail"),
                body: nil,
                baseURL: baseURL,
                operationID: "getFail"
            ) { req, reqBody, _ in
                capture.record(request: req, bodyText: try await collect(reqBody))
                return (HTTPResponse(status: .ok), nil)
            }
        }
        #expect(capture.callCount == 0)
    }

    @Test func exampleIdHeaderNarrowsAndResolvesBodyFromResponseMap() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/greet",
                method: .get,
                statusCode: 200,
                exampleId: "primary",
                body: nil,
                contentType: "application/json"
            ),
            MockOverride(
                path: "/api/greet",
                method: .get,
                statusCode: 200,
                exampleId: "alt",
                body: nil,
                contentType: "application/json"
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let responseMap: KawarimiMockResponseResolver.NestedResponseMap = [
            "GET:/api/greet": [
                200: [
                    "primary": (body: "{\"which\":\"primary\"}", contentType: "application/json"),
                    "alt": (body: "{\"which\":\"alt\"}", contentType: "application/json"),
                ],
            ],
        ]
        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: responseMap)
        let capture = NextCapture()

        var request = HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/greet")
        request.headerFields[HTTPField.Name(KawarimiMockRequestHeaders.exampleId)!] = "alt"

        let (response, body) = try await middleware.intercept(
            request,
            body: nil,
            baseURL: baseURL,
            operationID: "getGreeting"
        ) { req, reqBody, _ in
            capture.record(request: req, bodyText: try await collect(reqBody))
            return (HTTPResponse(status: .ok), nil)
        }

        #expect(capture.callCount == 0)
        #expect(response.status == .ok)
        #expect(try await collect(body) == "{\"which\":\"alt\"}")
    }

    @Test func emptyBodyAndContentTypeProducesNilBodyAndNoContentTypeHeader() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/items/1",
                method: .delete,
                statusCode: 204,
                body: nil,
                contentType: nil
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let responseMap: KawarimiMockResponseResolver.NestedResponseMap = [
            "DELETE:/api/items/1": [
                204: [
                    KawarimiExampleIds.defaultResponseMapKey: (body: "", contentType: ""),
                ],
            ],
        ]
        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: responseMap)
        let (response, body) = try await middleware.intercept(
            HTTPRequest(method: .delete, scheme: nil, authority: nil, path: "/items/1"),
            body: nil,
            baseURL: baseURL,
            operationID: "deleteItem"
        ) { _, _, _ in
            Issue.record("next should not be called")
            return (HTTPResponse(status: .ok), nil)
        }

        #expect(response.status == .noContent)
        #expect(response.headerFields[.contentType] == nil)
        #expect(body == nil)
    }

    @Test func delayIsInterruptedByCancellation() async throws {
        let (store, dir) = try await makeStore(overrides: [
            MockOverride(
                path: "/api/slow",
                method: .get,
                statusCode: 200,
                body: "{}",
                contentType: "application/json",
                delayMs: 5_000
            ),
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let middleware = KawarimiOverrideMiddleware(store: store, responseMap: [:])
        let task = Task {
            try await middleware.intercept(
                HTTPRequest(method: .get, scheme: nil, authority: nil, path: "/slow"),
                body: nil,
                baseURL: baseURL,
                operationID: "getSlow"
            ) { _, _, _ in
                (HTTPResponse(status: .ok), nil)
            }
        }
        try await Task.sleep(for: .milliseconds(30))
        task.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }
}
