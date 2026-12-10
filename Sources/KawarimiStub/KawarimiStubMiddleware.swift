import Foundation
import HTTPTypes
import KawarimiCore
import OpenAPIRuntime

public enum KawarimiStubError: Error, Sendable, Equatable {
    /// No scenario, enabled override, registered `on` handler, or documented 2xx response exists for this operation.
    case noStub(operationID: String)
}

/// In-process stub for generated OpenAPI clients (`ClientMiddleware`); never calls `next`.
///
/// Resolution order: scenario headers, enabled override, registered ``on(_:_:)`` handler,
/// then the operation's lowest documented 2xx response.
/// To reach the network, build the `Client` without this middleware.
public struct KawarimiStubMiddleware: ClientMiddleware {
    public typealias OperationHandler = @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)

    public let store: KawarimiConfigStore
    public let responseMap: KawarimiMockResponseResolver.NestedResponseMap
    private let defaultResponsesByOperationID: [String: KawarimiDynamicMockResponse]
    private let handlersByOperationID: [String: OperationHandler]

    public init(
        store: KawarimiConfigStore,
        responseMap: KawarimiMockResponseResolver.NestedResponseMap,
        endpoints: [any SpecEndpointProviding]
    ) {
        self.store = store
        self.responseMap = responseMap
        var defaults: [String: KawarimiDynamicMockResponse] = [:]
        for endpoint in endpoints where defaults[endpoint.operationId] == nil {
            if let response = Self.defaultSuccessResponse(endpoint.responseList) {
                defaults[endpoint.operationId] = response
            }
        }
        self.defaultResponsesByOperationID = defaults
        self.handlersByOperationID = [:]
    }

    private init(
        store: KawarimiConfigStore,
        responseMap: KawarimiMockResponseResolver.NestedResponseMap,
        defaultResponsesByOperationID: [String: KawarimiDynamicMockResponse],
        handlersByOperationID: [String: OperationHandler]
    ) {
        self.store = store
        self.responseMap = responseMap
        self.defaultResponsesByOperationID = defaultResponsesByOperationID
        self.handlersByOperationID = handlersByOperationID
    }

    /// Returns a new middleware with `handler` registered for `operationID` (last registration wins).
    /// The receiver is unchanged; assign or chain the result.
    public func on(_ operationID: String, _ handler: @escaping OperationHandler) -> KawarimiStubMiddleware {
        var handlers = handlersByOperationID
        handlers[operationID] = handler
        return KawarimiStubMiddleware(
            store: store,
            responseMap: responseMap,
            defaultResponsesByOperationID: defaultResponsesByOperationID,
            handlersByOperationID: handlers
        )
    }

    public func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        // Client request paths are relative to the server URL, while persisted overrides,
        // scenarios, and `responseMap` keys carry the full path the server would see.
        let requestPath = Self.serverRequestPath(baseURL: baseURL, requestPath: request.path)
        let pathPrefix = await store.pathPrefix
        let overrides = await store.overrides()
        let scenarios = await store.scenarios()

        let scenarioIdField = HTTPField.Name(KawarimiScenarioHeaders.scenarioId)!
        let kawarimiIdField = HTTPField.Name(KawarimiScenarioHeaders.kawarimiId)!
        let exampleIdField = HTTPField.Name(KawarimiMockRequestHeaders.exampleId)!
        let resolution = KawarimiMockRequestResolver.resolve(
            scenarios: scenarios,
            overrides: overrides,
            responseMap: responseMap,
            requestPath: requestPath,
            method: request.method,
            operationID: operationID,
            pathPrefix: pathPrefix,
            scenarioIdHeaderRaw: request.headerFields[scenarioIdField],
            kawarimiIdHeaderRaw: request.headerFields[kawarimiIdField],
            exampleIdHeaderRaw: request.headerFields[exampleIdField]
        )

        switch resolution.outcome {
        case .scenario(let resolved, let nextKawarimiId, let delayMs, let failureMode):
            try await applyMockTiming(failureMode: failureMode, delayMs: delayMs)
            var (response, responseBody) = makeResponse(resolved)
            if let nextKawarimiId {
                response.headerFields[HTTPField.Name(KawarimiScenarioHeaders.nextKawarimiId)!] = nextKawarimiId
            }
            return (response, responseBody)
        case .override(let resolved, let delayMs, let failureMode, _):
            try await applyMockTiming(failureMode: failureMode, delayMs: delayMs)
            return makeResponse(resolved)
        case .miss:
            break
        }

        if let handler = handlersByOperationID[operationID] {
            return try await handler(request, body, baseURL)
        }

        guard let fallback = defaultResponsesByOperationID[operationID] else {
            throw KawarimiStubError.noStub(operationID: operationID)
        }
        return makeResponse(fallback)
    }

    static func serverRequestPath(baseURL: URL, requestPath: String?) -> String {
        KawarimiRequestPath.serverRequestPath(baseURL: baseURL, requestPath: requestPath)
    }

    static func defaultSuccessResponse(_ responses: [any SpecMockResponseProviding]) -> KawarimiDynamicMockResponse? {
        let successes = responses.filter { (200..<300).contains($0.statusCode) }
        guard let lowest = successes.map(\.statusCode).min() else { return nil }
        let candidates = successes.filter { $0.statusCode == lowest }
        let chosen = candidates.first {
            KawarimiExampleIds.responseMapLookupKey(forOverrideExampleId: $0.exampleId)
                == KawarimiExampleIds.defaultResponseMapKey
        } ?? candidates[0]
        return KawarimiDynamicMockResponse(
            statusCode: chosen.statusCode,
            body: chosen.body,
            contentType: chosen.contentType
        )
    }

    private func makeResponse(_ resolved: KawarimiDynamicMockResponse) -> (HTTPResponse, HTTPBody?) {
        var response = HTTPResponse(status: .init(code: resolved.statusCode))
        if !resolved.contentType.isEmpty {
            response.headerFields[.contentType] = resolved.contentType
        }
        if resolved.body.isEmpty, resolved.contentType.isEmpty {
            return (response, nil)
        }
        return (response, HTTPBody(resolved.body))
    }

    private func applyMockTiming(failureMode: MockFailureMode?, delayMs: Int?) async throws {
        try await MockFailureBehavior.applyIfNeeded(failureMode)
        if let ms = delayMs, ms > 0 {
            try await Task.sleep(for: .milliseconds(ms))
        }
    }
}
