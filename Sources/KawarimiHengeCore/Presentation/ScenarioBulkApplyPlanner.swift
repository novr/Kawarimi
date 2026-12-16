import KawarimiCore

package struct ScenarioBulkState: Sendable, Equatable {
    package let targetCount: Int
    package let enabledTargetCount: Int
    package let anyResolvableEnabled: Bool
    package let hasCustomBody: Bool

    package var isFullyEnabled: Bool {
        targetCount > 0 && enabledTargetCount == targetCount
    }
}

package enum ScenarioBulkApplyPlanner {
    package static func state(
        for scenario: KawarimiScenario,
        overrides: [MockOverride],
        pathPrefix: String
    ) -> ScenarioBulkState {
        let resolved = resolvedCases(for: scenario, in: overrides)
        let targets = representativeTargets(for: scenario, resolved: resolved, pathPrefix: pathPrefix)
        let enabledTargetCount = targets.filter(\.isEnabled).count
        let anyResolvableEnabled = resolved.contains { $0.override.isEnabled }
        let hasCustomBody = targets.contains(where: \.hasEffectiveCustomBody)
        return ScenarioBulkState(
            targetCount: targets.count,
            enabledTargetCount: enabledTargetCount,
            anyResolvableEnabled: anyResolvableEnabled,
            hasCustomBody: hasCustomBody
        )
    }

    /// Plans peer disables first, then representative target enables, preserving the 1-enabled-row-per-operation invariant.
    package static func planEnable(
        scenario: KawarimiScenario,
        overrides: [MockOverride],
        pathPrefix: String,
        resetBodyToCatalog: Bool
    ) -> [MockOverride] {
        let resolved = resolvedCases(for: scenario, in: overrides)
        let targets = representativeTargets(for: scenario, resolved: resolved, pathPrefix: pathPrefix)
        guard !targets.isEmpty else { return [] }

        let targetRowIds = Set(targets.compactMap(\.rowId))
        var updates: [MockOverride] = []
        var disabledPeerIndices: Set<Int> = []

        for (index, candidate) in overrides.enumerated() {
            if let rowId = candidate.rowId, targetRowIds.contains(rowId) {
                continue
            }
            let isPeer = targets.contains { target in
                OverrideListQueries.peerShouldBeDisabledWhenSavingEnabledRow(
                    saved: target,
                    peer: candidate,
                    pathPrefix: pathPrefix
                )
            }
            if isPeer, disabledPeerIndices.insert(index).inserted {
                var disabled = candidate
                disabled.isEnabled = false
                updates.append(disabled)
            }
        }

        for target in targets {
            var updated = target
            updated.isEnabled = true
            if resetBodyToCatalog {
                // KawarimiConfigStore.normalize converts empty body/contentType to nil;
                // matching that canonical form keeps repeated applies idempotent.
                updated.body = nil
                updated.contentType = nil
            }
            if updated != target {
                updates.append(updated)
            }
        }

        return updates
    }

    /// Disables every enabled resolvable override referenced by `scenario` (including non-representative cases).
    package static func planDisable(
        scenario: KawarimiScenario,
        overrides: [MockOverride]
    ) -> [MockOverride] {
        resolvedCases(for: scenario, in: overrides).compactMap { entry in
            guard entry.override.isEnabled else { return nil }
            var disabled = entry.override
            disabled.isEnabled = false
            return disabled
        }
    }

    private struct ResolvedCase {
        let scenarioCase: KawarimiScenarioCase
        let override: MockOverride
    }

    private static func resolvedCases(
        for scenario: KawarimiScenario,
        in overrides: [MockOverride]
    ) -> [ResolvedCase] {
        let normalizedInitial = KawarimiScenarioTokens.normalize(scenario.initial)
        var indexByRowId: [MockOverrideRowID: Int] = [:]
        var result: [ResolvedCase] = []
        for scase in scenario.cases {
            if let existingIndex = indexByRowId[scase.rowId] {
                if let normalizedInitial,
                   KawarimiScenarioTokens.normalize(scase.kawarimiId) == normalizedInitial {
                    result[existingIndex] = ResolvedCase(
                        scenarioCase: scase,
                        override: result[existingIndex].override
                    )
                }
                continue
            }
            guard let stored = OverrideListQueries.storedOverride(forRowId: scase.rowId, in: overrides) else {
                continue
            }
            indexByRowId[scase.rowId] = result.count
            result.append(ResolvedCase(scenarioCase: scase, override: stored))
        }
        return result
    }

    /// Picks one representative row per OpenAPI operation (preferring `scenario.initial`, else first occurrence).
    private static func representativeTargets(
        for scenario: KawarimiScenario,
        resolved: [ResolvedCase],
        pathPrefix: String
    ) -> [MockOverride] {
        let normalizedInitial = KawarimiScenarioTokens.normalize(scenario.initial)
        var groups: [[ResolvedCase]] = []

        for entry in resolved {
            if let idx = groups.firstIndex(where: { group in
                guard let first = group.first else { return false }
                return first.override.method == entry.override.method
                    && OverrideListQueries.sameOpenAPIOperation(first.override, entry.override, pathPrefix: pathPrefix)
            }) {
                groups[idx].append(entry)
            } else {
                groups.append([entry])
            }
        }

        return groups.compactMap { group in
            if let normalizedInitial,
               let initialMatch = group.first(where: {
                   KawarimiScenarioTokens.normalize($0.scenarioCase.kawarimiId) == normalizedInitial
               }) {
                return initialMatch.override
            }
            return group.first?.override
        }
    }
}
