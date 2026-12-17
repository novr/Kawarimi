import HTTPTypes
import KawarimiCore
import Testing
@testable import KawarimiHengeCore

private struct FakeSpecResponse: SpecMockResponseProviding {
    var statusCode: Int
    var contentType: String
    var body: String
    var exampleId: String?
    var summary: String?
    var description: String?
}

private struct FakeSpecEndpoint: SpecEndpointProviding {
    var path: String
    var method: HTTPRequest.Method
    var operationId: String
    var responseList: [any SpecMockResponseProviding]
}

@Test func scenarioBrowserPresentationBuildsEndpointRowKeyFromCaseEndpoint() {
    let rowId = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-000000000001")!
    let scenario = KawarimiScenario(
        scenarioId: "greet",
        initial: "success",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "success",
                next: "formal",
                rowId: rowId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
        ]
    )
    let items = ScenarioBrowserPresentation.items(from: [scenario])
    #expect(items.count == 1)
    #expect(items[0].caseItems.count == 1)
    #expect(items[0].caseItems[0].id == rowId.rawValue)
    let rowKey = items[0].caseItems[0].endpointRowKey
    #expect(rowKey?.method == HTTPRequest.Method.get)
    #expect(rowKey?.path == "/api/greet")
    #expect(items[0].displayDescription == nil)
}

@Test func scenarioBrowserItemTrimsDisplayDescriptionAndOmitsBlank() {
    let items = ScenarioBrowserPresentation.items(from: [
        KawarimiScenario(scenarioId: "withText", initial: "a", description: "  Multi-step checkout  \n"),
        KawarimiScenario(scenarioId: "blank", initial: "a", description: "   \n\t "),
        KawarimiScenario(scenarioId: "missing", initial: "a"),
    ])
    #expect(items[0].displayDescription == "Multi-step checkout")
    #expect(items[1].displayDescription == nil)
    #expect(items[2].displayDescription == nil)
}

@MainActor
@Test func selectOverrideOpensStoredRowMatchingRowIdAndPreservesRowId() {
    let rowId = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-000000000002")!
    let endpoints: [any SpecEndpointProviding] = [
        FakeSpecEndpoint(
            path: "/api/greet",
            method: .get,
            operationId: "getGreeting",
            responseList: [
                FakeSpecResponse(
                    statusCode: 200,
                    contentType: "application/json",
                    body: "{}",
                    exampleId: "success",
                    summary: nil,
                    description: nil
                ),
                FakeSpecResponse(
                    statusCode: 200,
                    contentType: "application/json",
                    body: "{}",
                    exampleId: "formal",
                    summary: nil,
                    description: nil
                ),
            ]
        ),
    ]
    let overrides = [
        MockOverride(
            name: "getGreeting",
            rowId: MockOverrideRowID(rawValue: "00000000-0000-0000-0000-000000000001")!,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            exampleId: "success",
            isEnabled: true,
            body: "{\"message\":\"Hello\"}",
            contentType: "application/json"
        ),
        MockOverride(
            name: "getGreeting",
            rowId: rowId,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            exampleId: "formal",
            isEnabled: false,
            body: "{\"message\":\"Good day\"}",
            contentType: "application/json"
        ),
    ]
    let store = OverrideEditorStore()
    let ok = store.selectOverride(
        rowId: rowId,
        pathPrefix: "/api",
        endpoints: endpoints,
        overrides: overrides
    )
    #expect(ok)
    #expect(store.detail?.mock.rowId == rowId)
    #expect(store.detail?.mock.exampleId == "formal")
    #expect(store.detail?.mock.body == "{\"message\":\"Good day\"}")
    #expect(store.detail?.mock.isEnabled == false)
    #expect(store.detail?.pinnedNumberedResponseChip == true)
    #expect(store.selectedRowKey?.path == "/api/greet")
    #expect(store.selectedRowKey?.method == .get)
}

@MainActor
@Test func selectOverrideDoesNotFallBackToPrimaryWhenChipWouldMiss() {
    // Disabled ghost-like custom status not listed as a named OpenAPI example chip pair —
    // still must open THIS rowId, not the enabled primary on the same endpoint.
    let targetRowId = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-000000000099")!
    let endpoints: [any SpecEndpointProviding] = [
        FakeSpecEndpoint(
            path: "/api/greet",
            method: .get,
            operationId: "getGreeting",
            responseList: [
                FakeSpecResponse(
                    statusCode: 200,
                    contentType: "application/json",
                    body: "{}",
                    exampleId: "success",
                    summary: nil,
                    description: nil
                ),
            ]
        ),
    ]
    let overrides = [
        MockOverride(
            name: "getGreeting",
            rowId: MockOverrideRowID(rawValue: "00000000-0000-0000-0000-000000000001")!,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            exampleId: "success",
            isEnabled: true,
            body: "{\"message\":\"Hello\"}",
            contentType: "application/json"
        ),
        MockOverride(
            name: "getGreeting",
            rowId: targetRowId,
            path: "/api/greet",
            method: .get,
            statusCode: 503,
            exampleId: nil,
            isEnabled: false,
            body: "{\"error\":\"down\"}",
            contentType: "application/json"
        ),
    ]
    let store = OverrideEditorStore()
    #expect(
        store.selectOverride(
            rowId: targetRowId,
            pathPrefix: "/api",
            endpoints: endpoints,
            overrides: overrides
        )
    )
    #expect(store.detail?.mock.rowId == targetRowId)
    #expect(store.detail?.mock.statusCode == 503)
    #expect(store.detail?.mock.isEnabled == false)
}

@MainActor
@Test func selectOverrideReturnsFalseWhenRowIdMissing() {
    let store = OverrideEditorStore()
    let missing = MockOverrideRowID(rawValue: "00000000-0000-0000-0000-0000000000ff")!
    let ok = store.selectOverride(
        rowId: missing,
        pathPrefix: "/api",
        endpoints: [
            FakeSpecEndpoint(
                path: "/api/greet",
                method: .get,
                operationId: "getGreeting",
                responseList: [
                    FakeSpecResponse(
                        statusCode: 200,
                        contentType: "application/json",
                        body: "{}",
                        exampleId: nil,
                        summary: nil,
                        description: nil
                    ),
                ]
            ),
        ],
        overrides: []
    )
    #expect(!ok)
    #expect(store.detail == nil)
    #expect(
        !ScenarioBrowserPresentation.canNavigate(
            rowId: missing,
            pathPrefix: "/api",
            endpoints: [
                FakeSpecEndpoint(
                    path: "/api/greet",
                    method: .get,
                    operationId: "getGreeting",
                    responseList: []
                ),
            ],
            overrides: []
        )
    )
}

@Test func scenarioBulkEnableDisablesPeersFirstAndPreservesBodyWhenNotResetting() {
    let userTargetId = MockOverrideRowID(rawValue: "10000000-0000-0000-0000-000000000001")!
    let userPeerId = MockOverrideRowID(rawValue: "10000000-0000-0000-0000-000000000002")!
    let itemsTargetId = MockOverrideRowID(rawValue: "10000000-0000-0000-0000-000000000003")!
    let unrelatedId = MockOverrideRowID(rawValue: "10000000-0000-0000-0000-000000000004")!

    let scenario = KawarimiScenario(
        scenarioId: "home",
        initial: "ok",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "ok",
                rowId: userTargetId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/user")
            ),
            KawarimiScenarioCase(
                kawarimiId: "ok",
                rowId: itemsTargetId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/items")
            ),
        ]
    )
    let overrides = [
        MockOverride(
            name: "getUser",
            rowId: userTargetId,
            path: "/api/user",
            method: .get,
            statusCode: 200,
            isEnabled: false,
            body: #"{"edited":true}"#,
            contentType: "application/json"
        ),
        MockOverride(
            name: "getUser",
            rowId: userPeerId,
            path: "/api/user",
            method: .get,
            statusCode: 500,
            isEnabled: true
        ),
        MockOverride(
            name: "getItems",
            rowId: itemsTargetId,
            path: "/api/items",
            method: .get,
            statusCode: 200,
            isEnabled: false
        ),
        MockOverride(
            name: "getOther",
            rowId: unrelatedId,
            path: "/api/other",
            method: .get,
            statusCode: 200,
            isEnabled: true
        ),
    ]

    let state = ScenarioBulkApplyPlanner.state(for: scenario, overrides: overrides, pathPrefix: "/api")
    #expect(state.targetCount == 2)
    #expect(state.enabledTargetCount == 0)
    #expect(!state.isFullyEnabled)
    #expect(state.hasCustomBody)

    let updates = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: overrides,
        pathPrefix: "/api",
        resetBodyToCatalog: false
    )
    #expect(updates.count == 3)
    #expect(updates[0].rowId == userPeerId)
    #expect(!updates[0].isEnabled)
    #expect(updates[1].rowId == userTargetId)
    #expect(updates[1].isEnabled)
    #expect(updates[1].body == #"{"edited":true}"#)
    #expect(updates[2].rowId == itemsTargetId)
    #expect(updates[2].isEnabled)
}

@Test func scenarioBulkEnableResetBodyClearsCustomBodyAndIsIdempotent() {
    let rowId = MockOverrideRowID(rawValue: "20000000-0000-0000-0000-000000000001")!
    let scenario = KawarimiScenario(
        scenarioId: "greet",
        initial: "ok",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "ok",
                rowId: rowId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
        ]
    )
    let edited = MockOverride(
        name: "getGreeting",
        rowId: rowId,
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        isEnabled: true,
        body: #"{"custom":1}"#,
        contentType: "application/json"
    )

    let keepUpdates = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: [edited],
        pathPrefix: "/api",
        resetBodyToCatalog: false
    )
    #expect(keepUpdates.isEmpty)

    let resetUpdates = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: [edited],
        pathPrefix: "/api",
        resetBodyToCatalog: true
    )
    #expect(resetUpdates.count == 1)
    #expect(resetUpdates[0].isEnabled)
    #expect(resetUpdates[0].body == nil)
    #expect(resetUpdates[0].contentType == nil)

    let secondReset = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: resetUpdates,
        pathPrefix: "/api",
        resetBodyToCatalog: true
    )
    #expect(secondReset.isEmpty)
}

@Test func scenarioBulkEnablePicksInitialRepresentativeWhenSameOperationHasMultipleCases() {
    let formalId = MockOverrideRowID(rawValue: "30000000-0000-0000-0000-000000000001")!
    let successId = MockOverrideRowID(rawValue: "30000000-0000-0000-0000-000000000002")!
    let scenario = KawarimiScenario(
        scenarioId: "greet-flow",
        initial: "success",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "formal",
                rowId: formalId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
            KawarimiScenarioCase(
                kawarimiId: "success",
                next: "formal",
                rowId: successId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
        ]
    )
    let overrides = [
        MockOverride(
            name: "getGreeting",
            rowId: formalId,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            exampleId: "formal",
            isEnabled: true
        ),
        MockOverride(
            name: "getGreeting",
            rowId: successId,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            exampleId: "success",
            isEnabled: false
        ),
    ]

    let state = ScenarioBulkApplyPlanner.state(for: scenario, overrides: overrides, pathPrefix: "/api")
    #expect(state.targetCount == 1)
    #expect(state.enabledTargetCount == 0)
    #expect(state.anyResolvableEnabled)

    let updates = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: overrides,
        pathPrefix: "/api",
        resetBodyToCatalog: false
    )
    #expect(updates.count == 2)
    #expect(updates[0].rowId == formalId)
    #expect(!updates[0].isEnabled)
    #expect(updates[1].rowId == successId)
    #expect(updates[1].isEnabled)
}

@Test func scenarioBulkDisableTurnsOffAllResolvableEnabledRowsAndSkipsUnresolvable() {
    let resolvedId = MockOverrideRowID(rawValue: "40000000-0000-0000-0000-000000000001")!
    let missingId = MockOverrideRowID(rawValue: "40000000-0000-0000-0000-000000000099")!
    let scenario = KawarimiScenario(
        scenarioId: "partial",
        initial: "ok",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "ok",
                rowId: resolvedId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
            KawarimiScenarioCase(
                kawarimiId: "missing",
                rowId: missingId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/missing")
            ),
        ]
    )
    let enabled = MockOverride(
        name: "getGreeting",
        rowId: resolvedId,
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        isEnabled: true
    )

    let disableUpdates = ScenarioBulkApplyPlanner.planDisable(scenario: scenario, overrides: [enabled])
    #expect(disableUpdates.count == 1)
    #expect(disableUpdates[0].rowId == resolvedId)
    #expect(!disableUpdates[0].isEnabled)

    let alreadyDisabled = ScenarioBulkApplyPlanner.planDisable(scenario: scenario, overrides: disableUpdates)
    #expect(alreadyDisabled.isEmpty)
}

@Test func scenarioBulkEnableDuplicateRowIdStillPrefersLaterInitialCase() {
    let otherId = MockOverrideRowID(rawValue: "50000000-0000-0000-0000-000000000001")!
    let sharedId = MockOverrideRowID(rawValue: "50000000-0000-0000-0000-000000000002")!
    let scenario = KawarimiScenario(
        scenarioId: "dup-row",
        initial: "start",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "first",
                rowId: otherId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
            KawarimiScenarioCase(
                kawarimiId: "retry",
                rowId: sharedId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
            KawarimiScenarioCase(
                kawarimiId: "start",
                rowId: sharedId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
        ]
    )
    let overrides = [
        MockOverride(name: "getGreeting", rowId: otherId, path: "/api/greet", method: .get, statusCode: 200, exampleId: "first", isEnabled: false),
        MockOverride(name: "getGreeting", rowId: sharedId, path: "/api/greet", method: .get, statusCode: 200, exampleId: "start", isEnabled: false),
    ]

    let updates = ScenarioBulkApplyPlanner.planEnable(
        scenario: scenario,
        overrides: overrides,
        pathPrefix: "/api",
        resetBodyToCatalog: false
    )
    #expect(updates.count == 1)
    #expect(updates[0].rowId == sharedId)
    #expect(updates[0].isEnabled)
}

@Test func scenarioBrowserPresentationPrecomputesBulkStateAndCaseRowFlags() {
    let rowId = MockOverrideRowID(rawValue: "60000000-0000-0000-0000-000000000001")!
    let scenario = KawarimiScenario(
        scenarioId: "greet",
        initial: "ok",
        cases: [
            KawarimiScenarioCase(
                kawarimiId: "ok",
                rowId: rowId,
                endpoint: KawarimiScenarioEndpoint(method: "GET", path: "/api/greet")
            ),
        ]
    )
    let overrides = [
        MockOverride(
            name: "getGreeting",
            rowId: rowId,
            path: "/api/greet",
            method: .get,
            statusCode: 200,
            isEnabled: true,
            body: #"{"edited":true}"#,
            contentType: "application/json"
        ),
    ]

    let items = ScenarioBrowserPresentation.items(
        from: [scenario],
        overrides: overrides,
        pathPrefix: "/api"
    )
    #expect(items.count == 1)
    #expect(items[0].bulkState.isFullyEnabled)
    #expect(items[0].bulkState.hasCustomBody)
    #expect(items[0].caseItems[0].isOverrideEnabled)
    #expect(items[0].caseItems[0].hasCustomBody)
}
