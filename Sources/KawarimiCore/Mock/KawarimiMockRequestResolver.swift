import Foundation
import HTTPTypes

package struct KawarimiMockRequestResolution: Sendable, Equatable {
    package enum Outcome: Sendable, Equatable {
        case scenario(
            response: KawarimiDynamicMockResponse,
            nextKawarimiId: String?,
            delayMs: Int?,
            failureMode: MockFailureMode?
        )
        case override(
            response: KawarimiDynamicMockResponse,
            delayMs: Int?,
            failureMode: MockFailureMode?,
            matchCount: Int
        )
        case miss
    }

    package let outcome: Outcome
    package let scenarioFallbackReason: KawarimiScenarioResolutionReason?

    package init(outcome: Outcome, scenarioFallbackReason: KawarimiScenarioResolutionReason? = nil) {
        self.outcome = outcome
        self.scenarioFallbackReason = scenarioFallbackReason
    }
}

package enum KawarimiMockRequestResolver {
    package static func resolve(
        scenarios: [KawarimiScenario],
        overrides: [MockOverride],
        responseMap: KawarimiMockResponseResolver.NestedResponseMap,
        requestPath: String,
        method: HTTPRequest.Method,
        operationID: String?,
        pathPrefix: String,
        scenarioIdHeaderRaw: String?,
        kawarimiIdHeaderRaw: String?,
        exampleIdHeaderRaw: String?
    ) -> KawarimiMockRequestResolution {
        var scenarioFallbackReason: KawarimiScenarioResolutionReason?
        if scenarioIdHeaderRaw != nil {
            let resolution = KawarimiScenarioResolver.resolve(
                scenarios: scenarios,
                overrides: overrides,
                responseMap: responseMap,
                requestPath: requestPath,
                method: method,
                scenarioIdHeaderRaw: scenarioIdHeaderRaw,
                kawarimiIdHeaderRaw: kawarimiIdHeaderRaw
            )
            switch resolution {
            case .matched(let resolved, let nextKawarimiId, let delayMs, let failureMode):
                return KawarimiMockRequestResolution(
                    outcome: .scenario(
                        response: resolved,
                        nextKawarimiId: nextKawarimiId,
                        delayMs: delayMs,
                        failureMode: failureMode
                    )
                )
            case .fallback(let reason):
                scenarioFallbackReason = reason
            }
        }

        let hits = MockOverrideRequestMatching.matchingEnabledOverrides(
            in: overrides,
            requestPath: requestPath,
            method: method,
            operationID: operationID,
            pathPrefix: pathPrefix,
            exampleIdHeaderRaw: exampleIdHeaderRaw
        )
        guard let override = hits.first else {
            return KawarimiMockRequestResolution(
                outcome: .miss,
                scenarioFallbackReason: scenarioFallbackReason
            )
        }

        let resolved = KawarimiDynamicMockResponseResolver.resolve(
            override: override,
            responseMap: responseMap,
            methodUppercased: method.rawValue.uppercased()
        )
        return KawarimiMockRequestResolution(
            outcome: .override(
                response: resolved,
                delayMs: override.delayMs,
                failureMode: override.failureMode,
                matchCount: hits.count
            ),
            scenarioFallbackReason: scenarioFallbackReason
        )
    }
}
