import HTTPTypes
import KawarimiCore

package struct ScenarioBrowserItem: Identifiable, Sendable {
    package let id: String
    package let scenario: KawarimiScenario
    package var caseItems: [ScenarioCaseItem]
    package let bulkState: ScenarioBulkState

    package var displayDescription: String? {
        guard let raw = scenario.description?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else {
            return nil
        }
        return raw
    }

    package init(
        _ scenario: KawarimiScenario,
        bulkState: ScenarioBulkState = ScenarioBulkState(
            targetCount: 0,
            enabledTargetCount: 0,
            anyResolvableEnabled: false,
            hasCustomBody: false
        ),
        caseItems: [ScenarioCaseItem]? = nil
    ) {
        id = scenario.scenarioId
        self.scenario = scenario
        self.bulkState = bulkState
        self.caseItems = caseItems ?? scenario.cases.map { ScenarioCaseItem($0) }
    }
}

package struct ScenarioCaseItem: Identifiable, Sendable {
    package let id: String
    package let scenarioCase: KawarimiScenarioCase
    package let isOverrideEnabled: Bool
    package let hasCustomBody: Bool

    package init(
        _ scenarioCase: KawarimiScenarioCase,
        isOverrideEnabled: Bool = false,
        hasCustomBody: Bool = false
    ) {
        id = scenarioCase.rowId.rawValue
        self.scenarioCase = scenarioCase
        self.isOverrideEnabled = isOverrideEnabled
        self.hasCustomBody = hasCustomBody
    }

    package var endpointRowKey: EndpointRowKey? {
        guard let method = scenarioCase.endpoint.normalizedMethod() else { return nil }
        return EndpointRowKey(method: method, path: scenarioCase.endpoint.normalizedPath())
    }
}

package enum ScenarioBrowserPresentation {
    package static func items(from scenarios: [KawarimiScenario]) -> [ScenarioBrowserItem] {
        scenarios.map { ScenarioBrowserItem($0) }
    }

    package static func items(
        from scenarios: [KawarimiScenario],
        overrides: [MockOverride],
        pathPrefix: String
    ) -> [ScenarioBrowserItem] {
        var overridesByRowId: [MockOverrideRowID: MockOverride] = [:]
        overridesByRowId.reserveCapacity(overrides.count)
        for ov in overrides {
            if let rowId = ov.rowId, overridesByRowId[rowId] == nil {
                overridesByRowId[rowId] = ov
            }
        }
        return scenarios.map { scenario in
            let bulkState = ScenarioBulkApplyPlanner.state(
                for: scenario,
                overrides: overrides,
                pathPrefix: pathPrefix
            )
            let caseItems = scenario.cases.map { scase in
                let stored = overridesByRowId[scase.rowId]
                return ScenarioCaseItem(
                    scase,
                    isOverrideEnabled: stored?.isEnabled ?? false,
                    hasCustomBody: stored?.hasEffectiveCustomBody ?? false
                )
            }
            return ScenarioBrowserItem(scenario, bulkState: bulkState, caseItems: caseItems)
        }
    }

    /// `true` when tapping the case can open a matching override row in the Endpoints tab.
    package static func canNavigate(
        rowId: MockOverrideRowID,
        pathPrefix: String,
        endpoints: [any SpecEndpointProviding],
        overrides: [MockOverride]
    ) -> Bool {
        OverrideExplorerDraftBootstrap.makeFreshDetail(
            rowId: rowId,
            pathPrefix: pathPrefix,
            endpoints: endpoints,
            overrides: overrides
        ) != nil
    }
}
