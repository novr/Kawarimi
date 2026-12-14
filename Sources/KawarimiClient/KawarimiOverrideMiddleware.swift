import Foundation
import HTTPTypes
import KawarimiCore
import OpenAPIRuntime

/// Client middleware that serves matched scenario or enabled override responses in-process
/// and delegates unmatched requests to `next` with Kawarimi control headers removed.
public struct KawarimiOverrideMiddleware: ClientMiddleware {
    public let store: KawarimiConfigStore
    public let responseMap: KawarimiMockResponseResolver.NestedResponseMap

    public init(
        store: KawarimiConfigStore,
        responseMap: KawarimiMockResponseResolver.NestedResponseMap
    ) {
        self.store = store
        self.responseMap = responseMap
    }

    public func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let requestPath = KawarimiRequestPath.serverRequestPath(baseURL: baseURL, requestPath: request.path)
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
            var forwarded = request
            forwarded.headerFields = stripKawarimiControlHeaders(from: request.headerFields)
            return try await next(forwarded, body, baseURL)
        }
    }

    private func stripKawarimiControlHeaders(from fields: HTTPFields) -> HTTPFields {
        var result = HTTPFields()
        for field in fields {
            if KawarimiProxyHeaders.isKawarimiControlHeader(name: field.name.rawName) {
                continue
            }
            result.append(field)
        }
        return result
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
