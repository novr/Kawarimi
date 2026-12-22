import Foundation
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

// MARK: - Endpoint filter

@Test func endpointFilterEmptyOrWhitespaceReturnsAllAndMatchesPathMethodOperationId() {
    let ep = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "listPets",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let single = [SpecEndpointItem(ep)]
    #expect(EndpointFilter.filter(single, searchText: "").map(\.id) == single.map(\.id))
    #expect(EndpointFilter.filter(single, searchText: "   ").map(\.id) == single.map(\.id))

    let a = FakeSpecEndpoint(path: "/api/v1/users", method: .get, operationId: "listUsers", responseList: [])
    let b = FakeSpecEndpoint(path: "/orders", method: .post, operationId: "createOrder", responseList: [])
    let items = [SpecEndpointItem(a), SpecEndpointItem(b)]
    #expect(EndpointFilter.filter(items, searchText: "users").map(\.id) == ["listUsers"])
    #expect(EndpointFilter.filter(items, searchText: "POST").map(\.id) == ["createOrder"])
    #expect(EndpointFilter.filter(items, searchText: "order").map(\.id) == ["createOrder"])
}

// MARK: - Save payload

@Test func savePayloadWhenDisabledSpecShapedClearsBodyKeepsStatus() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "list",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    // Template-matching body → `draftRepresentsSpecOnlyRowForSave`; Spec-only branch clears regardless of disabled payload shape.
    let mock = MockOverride(
        name: "list",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{}",
        contentType: "application/json"
    )
    let built = SavePayload.buildSaveInactive(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.statusCode == 200)
    #expect(built.exampleId == nil)
    #expect(built.body == nil)
}

@Test func savePayloadWhenDisabledWithEditedBodyOnDefaultSpecRowKeepsBody() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "list",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "list",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{ \"a\": 1 }",
        contentType: "application/json"
    )
    let built = SavePayload.buildSaveInactive(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.statusCode == 200)
    #expect(built.body == "{ \"a\": 1 }")
}

@Test func savePayloadWhenDisabledOnNonFirstSpecRowPreservesStatusCode() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .post,
        operationId: "create",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 201, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "create",
        path: "/pets",
        method: .post,
        statusCode: 201,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let built = SavePayload.buildSaveInactive(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.statusCode == 201)
    #expect(built.exampleId == nil)
    #expect(built.body == nil)
}

@Test func savePayloadWhenDisabledPreservesNamedExampleIdentity() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "list",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: "beta", summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "list",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: "beta",
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let built = SavePayload.buildSaveInactive(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.statusCode == 200)
    #expect(built.exampleId == "beta")
    #expect(built.body == nil)
}

@Test func savePayloadBuildWhenDisabledKeepsNonEmptyBody() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "list",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 201, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "list",
        path: "/pets",
        method: .get,
        statusCode: 201,
        exampleId: "created",
        isEnabled: false,
        body: "{\"id\":1}",
        contentType: "application/json"
    )
    let built = SavePayload.build(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.statusCode == 201)
    #expect(built.exampleId == "created")
    #expect(built.body == "{\"id\":1}")
}

@Test func savePayloadWhenEnabledPreservesStatusExampleAndBody() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "list",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "list",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: "beta",
        isEnabled: true,
        body: "{ }",
        contentType: "application/json"
    )
    let built = SavePayload.buildApplyPrimary(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == true)
    #expect(built.statusCode == 200)
    #expect(built.exampleId == "beta")
    #expect(built.body == "{ }")
}

// MARK: - Disable row planner

@Test func disablePlannerWhenEnabledWithoutUnsavedDraftIsNoOp() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let mock = MockOverride(path: "/x", method: .get, statusCode: 200, exampleId: nil, isEnabled: true, body: "{}", contentType: "application/json")
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [],
        hasUnsavedDraft: false
    )
    guard case .none = plan else {
        Issue.record("expected none")
        return
    }
}

@Test func disablePlannerWhenInactiveWithUnsavedDraftClearsLocally() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let mock = MockOverride(path: "/x", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: "{\"x\":1}", contentType: "application/json")
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [],
        hasUnsavedDraft: true
    )
    guard case .clearDraftLocally = plan else {
        Issue.record("expected clearDraftLocally")
        return
    }
}

@Test func disablePlannerWhenActiveWithoutStoredRowClearsDraftLocally() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let mock = MockOverride(path: "/x", method: .get, statusCode: 200, exampleId: nil, isEnabled: true, body: "{}", contentType: "application/json")
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [],
        hasUnsavedDraft: true
    )
    guard case .clearDraftLocally = plan else {
        Issue.record("expected clearDraftLocally")
        return
    }
}

@Test func disablePlannerWhenActiveWithStoredRowRemoves() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "op",
        path: "/x",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    let plan = DisableMockPlanner.plan(
        mock: stored,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [stored],
        hasUnsavedDraft: false
    )
    guard case let .removeThenReset(storedRow, _) = plan else {
        Issue.record("expected removeThenReset")
        return
    }
    #expect(storedRow.statusCode == 200)
    #expect(storedRow.path == "/x")
}

@Test func disablePlannerWhenInactiveWithStoredRowRemoves() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "op",
        path: "/x",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{}",
        contentType: "application/json"
    )
    let mock = stored
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [stored],
        hasUnsavedDraft: false
    )
    guard case let .removeThenReset(storedRow, cleared) = plan else {
        Issue.record("expected removeThenReset")
        return
    }
    #expect(storedRow.statusCode == 200)
    #expect(cleared.isEnabled == false)
    #expect(cleared.statusCode == 200)
    #expect(cleared.exampleId == nil)
}

@Test func removeIdentityUsesStoredPathAndExampleId() {
    let rowId = MockOverrideRowID(rawValue: UUID().uuidString)!
    let stored = MockOverride(
        name: "getGreeting",
        rowId: rowId,
        path: "/api/wrong-path",
        method: .get,
        statusCode: 200,
        exampleId: "success",
        isEnabled: true,
        body: "{\"message\":\"Hello\"}",
        contentType: "application/json"
    )
    let wire = OverrideListQueries.removeIdentity(for: stored, operationId: "getGreeting")
    #expect(wire.path == "/api/wrong-path")
    #expect(wire.rowId == rowId)
    #expect(wire.exampleId == "success")
    #expect(wire.statusCode == 200)
    #expect(wire.isEnabled == false)
    #expect(wire.body == nil)
}

@Test func isSameOverrideRowUsesRowIdWhenBothPresent() {
    let rowId = MockOverrideRowID(rawValue: UUID().uuidString)!
    let a = MockOverride(
        rowId: rowId,
        path: "/api/one",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true
    )
    let b = MockOverride(
        rowId: rowId,
        path: "/api/two",
        method: .post,
        statusCode: 404,
        exampleId: "x",
        isEnabled: false
    )
    #expect(OverrideListQueries.isSameOverrideRow(a, b, pathPrefix: "/api"))
}

@Test func isSameOverrideRowRejectsMixedRowIdPresence() {
    let rowId = MockOverrideRowID(rawValue: UUID().uuidString)!
    let withRowId = MockOverride(
        rowId: rowId,
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: nil
    )
    let withoutRowId = MockOverride(
        rowId: nil,
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: nil
    )
    #expect(!OverrideListQueries.isSameOverrideRow(withRowId, withoutRowId, pathPrefix: "/api"))
}

@Test func storedOverrideForDelFindsLegacyRowWithoutExampleId() {
    let formalBody = "{\"message\":\"Good day from API\"}"
    let endpoint = FakeSpecEndpoint(
        path: "/api/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"message\":\"Hello from API\"}", exampleId: "success", summary: nil, description: nil),
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: formalBody, exampleId: "formal", summary: nil, description: nil),
        ]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: formalBody,
        contentType: "application/json"
    )
    let mock = MockOverride(
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: "formal",
        isEnabled: false,
        body: formalBody,
        contentType: "application/json"
    )
    let found = OverrideListQueries.storedOverrideForDel(
        mock: mock,
        rowKey: item.rowKey,
        endpoint: endpoint,
        operationId: "getGreeting",
        pathPrefix: "/api",
        in: [stored]
    )
    #expect(found?.exampleId == nil)
    #expect(found?.body == formalBody)
}

@Test func disablePlannerRemovesLegacyRowWithoutExampleIdWhenFormalChipSelected() {
    let formalBody = "{\"message\":\"Good day from API\"}"
    let endpoint = FakeSpecEndpoint(
        path: "/api/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"message\":\"Hello from API\"}", exampleId: "success", summary: nil, description: nil),
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: formalBody, exampleId: "formal", summary: nil, description: nil),
        ]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: formalBody,
        contentType: "application/json"
    )
    let mock = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: "formal",
        isEnabled: false,
        body: formalBody,
        contentType: "application/json"
    )
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [stored],
        hasUnsavedDraft: false
    )
    guard case let .removeThenReset(storedRow, _) = plan else {
        Issue.record("expected removeThenReset")
        return
    }
    #expect(storedRow.exampleId == nil)
    #expect(storedRow.body == formalBody)
}

@Test func disablePlannerWhenInactiveWithoutRowIsNoOp() {
    let endpoint = FakeSpecEndpoint(
        path: "/x",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let mock = MockOverride(path: "/x", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: nil, contentType: nil)
    let plan = DisableMockPlanner.plan(
        mock: mock,
        endpoint: endpoint,
        rowKey: item.rowKey,
        pathPrefix: "/api",
        overrides: [],
        hasUnsavedDraft: false
    )
    guard case .none = plan else {
        Issue.record("expected none")
        return
    }
}

// MARK: - Response chips

@Test func responseChipSpecOptionSelectedWhenMockOffAndNoStoredRow() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let mock = MockOverride(path: "/p", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: nil, contentType: nil)
    let specOpt = ResponseChip(
        id: ResponseChip.specRowId,
        statusCode: -1,
        exampleId: nil,
        label: ResponseChip.specChipLabel,
        isInactive: false
    )
    let selected = ResponseChips.chipIsSelected(
        option: specOpt,
        mock: mock,
        endpoint: endpoint
    )
    #expect(selected == true)
}

@Test func responseChipSpecWinsWhenDisabledStoredRowButDraftBodyCleared() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{\"k\":1}",
        contentType: "application/json"
    )
    let mock = MockOverride(path: "/p", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: nil, contentType: nil)
    let options = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [stored],
        pathPrefix: "/api"
    )
    let specOpt = options.first { $0.isSpec }!
    let row200 = options.first { $0.statusCode == 200 && !$0.isSpec }!
    #expect(
        ResponseChips.chipIsSelected(
            option: specOpt,
            mock: mock,
            endpoint: endpoint
        )
    )
    #expect(
        ResponseChips.chipIsSelected(
            option: row200,
            mock: mock,
            endpoint: endpoint
        ) == false
    )
}

@Test func responseChipSpecNotSelectedWhenDraftIsUnsavedCustomStatus() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let storedCustom = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 503,
        exampleId: "scratch",
        isEnabled: false,
        body: "{}",
        contentType: "application/json"
    )
    let mock = MockOverride(
        path: "/p",
        method: .get,
        statusCode: 503,
        exampleId: "scratch",
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let options = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [storedCustom],
        pathPrefix: "/api"
    )
    let specOpt = options.first { $0.isSpec }!
    let customChip = options.first { $0.statusCode == 503 && !$0.isSpec }!
    #expect(ResponseChips.chipIsSelected(option: specOpt, mock: mock, endpoint: endpoint) == false)
    #expect(ResponseChips.chipIsSelected(option: customChip, mock: mock, endpoint: endpoint))
}

@Test func responseChipStatusWinsWhenDisabledStoredRowAndDraftKeepsBody() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{\"k\":1}",
        contentType: "application/json"
    )
    let mock = MockOverride(
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{\"k\":1}",
        contentType: "application/json"
    )
    let options = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [stored],
        pathPrefix: "/api"
    )
    let specOpt = options.first { $0.isSpec }!
    let row200 = options.first { $0.statusCode == 200 && !$0.isSpec }!
    #expect(
        ResponseChips.chipIsSelected(
            option: specOpt,
            mock: mock,
            endpoint: endpoint
        ) == false
    )
    #expect(
        ResponseChips.chipIsSelected(
            option: row200,
            mock: mock,
            endpoint: endpoint
        )
    )
}

@Test func savePayloadSpecOnlyShapeIsDisabledFirstSpecRow() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let serverRow = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"x\":1}",
        contentType: "application/json"
    )
    let mock = MockOverride(path: "/p", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: nil, contentType: nil)
    #expect(serverRow.isEnabled)
    let built = SavePayload.buildApplyPrimary(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.body == nil)
    #expect(built.exampleId == nil)
    #expect(built.statusCode == 200)
}

@Test func savePayloadWhenMockOffDespiteStoredEnabledRowSendsDisable() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let serverRow = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"x\":1}",
        contentType: "application/json"
    )
    let mock = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{}",
        contentType: "application/json"
    )
    #expect(serverRow.isEnabled)
    let inactiveBuilt = SavePayload.buildSaveInactive(mock: mock, endpoint: endpoint)
    #expect(inactiveBuilt.isEnabled == false)
    let applyBuilt = SavePayload.buildApplyPrimary(mock: mock, endpoint: endpoint)
    // Draft matches spec template → build paths produce the Spec-only shape (store may remove instead of configure).
    #expect(applyBuilt.isEnabled == false)
}

@Test func savePayloadApplyPrimaryPromotesWhenBodyDiffersFromSpec() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let mock = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{\"x\":1}",
        contentType: "application/json"
    )
    let built = SavePayload.buildApplyPrimary(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == true)
    #expect(built.body == "{\"x\":1}")
}

@Test func savePayloadPreservesFailureMode() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let mock = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"x\":1}",
        contentType: "application/json",
        failureMode: .hang
    )
    let built = SavePayload.build(mock: mock, endpoint: endpoint)
    #expect(built.failureMode == .hang)
}

@Test func applyChipSpecClearsMock() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    var mock = MockOverride(
        path: "/p",
        method: .get,
        statusCode: 404,
        exampleId: "x",
        isEnabled: true,
        body: "{}",
        contentType: "application/json",
        delayMs: 500,
        failureMode: .hang
    )
    let specOpt = ResponseChip(
        id: ResponseChip.specRowId,
        statusCode: -1,
        exampleId: nil,
        label: ResponseChip.specChipLabel,
        isInactive: false
    )
    ResponseChips.applyChipSelection(
        option: specOpt,
        mock: &mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [],
        pathPrefix: "/api"
    )
    #expect(mock.isEnabled == false)
    #expect(mock.statusCode == 200)
    #expect(mock.exampleId == nil)
    #expect(mock.body == nil)
    #expect(mock.delayMs == nil) // Spec selection must clear a stale delay
    #expect(mock.failureMode == nil)
}

@Test func applyChipWithStoredRowCopiesStored() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"s\":true}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: "{\"k\":1}",
        contentType: "application/json",
        delayMs: 500,
        failureMode: .connectionClose
    )
    var mock = MockOverride(
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: nil,
        contentType: nil,
        delayMs: 999,
        failureMode: .hang
    )
    let rowOpt = ResponseChip(id: "200#__default", statusCode: 200, exampleId: nil, label: "200 OK", isInactive: true)
    ResponseChips.applyChipSelection(
        option: rowOpt,
        mock: &mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [stored],
        pathPrefix: "/api"
    )
    #expect(mock.isEnabled == false)
    #expect(mock.body == "{\"k\":1}")
    #expect(mock.delayMs == 500) // must adopt the stored row's delay, not keep the stale 999
    #expect(mock.failureMode == .connectionClose)
}

@Test func applyChipWithoutStoredEnablesAndSeedsFromSpec() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"s\":true}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    var mock = MockOverride(
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        delayMs: 500,
        failureMode: .hang
    )
    let rowOpt = ResponseChip(id: "200#__default", statusCode: 200, exampleId: nil, label: "200 OK", isInactive: false)
    ResponseChips.applyChipSelection(
        option: rowOpt,
        mock: &mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [],
        pathPrefix: "/api"
    )
    #expect(mock.isEnabled == true)
    #expect(mock.statusCode == 200)
    #expect(mock.body == "{\"s\":true}")
    #expect(mock.delayMs == nil) // New-custom branch must clear a stale delay
    #expect(mock.failureMode == nil)
}

@Test func chipOptionsIncludeSpecAndSpecRows() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: "named", summary: nil, description: nil),
        ]
    )
    let item = SpecEndpointItem(endpoint)
    let mock = MockOverride(path: "/p", method: .get, statusCode: 200, exampleId: nil, isEnabled: false, body: nil, contentType: nil)
    let opts = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [],
        pathPrefix: "/api"
    )
    #expect(opts.count == 3)
    #expect(opts.first?.isSpec == true)
    #expect(opts.first?.label == ResponseChip.specChipLabel)
}

@Test func chipOptionsOmitsSpecFollowGhostRowOnNamedExamples() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"message\":\"Hello\"}", exampleId: "success", summary: nil, description: nil),
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"message\":\"Formal\"}", exampleId: "formal", summary: nil, description: nil),
        ]
    )
    let item = SpecEndpointItem(endpoint)
    let storedGhost = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let mock = MockOverride(
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let opts = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [storedGhost],
        pathPrefix: "/api"
    )
    #expect(opts.count == 3)
    #expect(opts.filter { !$0.isSpec && $0.specResponseListIndex == nil }.isEmpty)
    #expect(OverrideListQueries.isSpecFollowGhostRow(storedGhost, endpoint: endpoint))
}

@Test func isSpecFollowGhostRowIsFalseForDisabledNoBodyRowWithFailureModeOnNamedSpecStatus() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/items",
        method: .get,
        operationId: "listItems",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "[]", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 500, contentType: "application/json", body: "{\"error\":true}", exampleId: "serverError", summary: nil, description: nil),
        ]
    )
    let rowKey = EndpointRowKey(method: .get, path: "/api/items")
    let stored = MockOverride(
        name: "listItems",
        path: "/api/items",
        method: .get,
        statusCode: 500,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        failureMode: .connectionClose
    )
    #expect(!OverrideListQueries.isSpecFollowGhostRow(stored, endpoint: endpoint))
    let customs = OverrideListQueries.customOverrides(
        for: rowKey,
        endpoint: endpoint,
        operationId: endpoint.operationId,
        pathPrefix: "/api",
        in: [stored]
    )
    #expect(customs.count == 1)
    #expect(customs[0].failureMode == .connectionClose)
}

@Test func chipOptionsListsDisabledNoBodyRowWithFailureModeWhenStatusHasNamedSpecExampleOnly() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/items",
        method: .get,
        operationId: "listItems",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "[]", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 500, contentType: "application/json", body: "{\"error\":true}", exampleId: "serverError", summary: nil, description: nil),
        ]
    )
    let item = SpecEndpointItem(endpoint)
    let stored = MockOverride(
        name: "listItems",
        path: "/api/items",
        method: .get,
        statusCode: 500,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        failureMode: .connectionClose
    )
    let mock = MockOverride(
        path: "/api/items",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let opts = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [stored],
        pathPrefix: "/api"
    )
    let supplemental = opts.filter { !$0.isSpec && $0.specResponseListIndex == nil }
    #expect(supplemental.count == 1)
    #expect(supplemental[0].statusCode == 500)
}

@Test func isSpecFollowGhostRowIsFalseForDisabledNoBodyRowWithFailureModeOnDefaultSpecStatus() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/fail",
        method: .get,
        operationId: "fail",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 500, contentType: "application/json", body: "{\"error\":true}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let stored = MockOverride(
        name: "fail",
        path: "/api/fail",
        method: .get,
        statusCode: 500,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        failureMode: .connectionClose
    )
    #expect(!OverrideListQueries.isSpecFollowGhostRow(stored, endpoint: endpoint))
}

@Test func draftRepresentsSpecOnlyRowForSaveIsFalseWhenFailureModeSet() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/fail",
        method: .get,
        operationId: "fail",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "fail",
        path: "/api/fail",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        failureMode: .connectionClose
    )
    #expect(!OverrideListQueries.draftRepresentsSpecOnlyRowForSave(mock: mock, endpoint: endpoint))
    let built = SavePayload.build(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.failureMode == .connectionClose)
    #expect(built.statusCode == 200)
    let specChip = ResponseChip(
        id: ResponseChip.specRowId,
        statusCode: -1,
        exampleId: nil,
        label: ResponseChip.specChipLabel,
        isInactive: false
    )
    #expect(!ResponseChips.chipIsSelected(option: specChip, mock: mock, endpoint: endpoint))
}

@Test func isSpecFollowGhostRowIsFalseForDisabledNoBodyRowWithDelayMsOnNamedSpecStatus() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/items",
        method: .get,
        operationId: "listItems",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "[]", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 500, contentType: "application/json", body: "{\"error\":true}", exampleId: "serverError", summary: nil, description: nil),
        ]
    )
    let rowKey = EndpointRowKey(method: .get, path: "/api/items")
    let stored = MockOverride(
        name: "listItems",
        path: "/api/items",
        method: .get,
        statusCode: 500,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        delayMs: 250
    )
    #expect(!OverrideListQueries.isSpecFollowGhostRow(stored, endpoint: endpoint))
    let customs = OverrideListQueries.customOverrides(
        for: rowKey,
        endpoint: endpoint,
        operationId: endpoint.operationId,
        pathPrefix: "/api",
        in: [stored]
    )
    #expect(customs.count == 1)
    #expect(customs[0].delayMs == 250)
}

@Test func draftRepresentsSpecOnlyRowForSaveIsFalseWhenDelayMsSet() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/fail",
        method: .get,
        operationId: "fail",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let mock = MockOverride(
        name: "fail",
        path: "/api/fail",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil,
        delayMs: 100
    )
    #expect(!OverrideListQueries.draftRepresentsSpecOnlyRowForSave(mock: mock, endpoint: endpoint))
    let built = SavePayload.build(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.delayMs == 100)
}

// MARK: - Primary override (Core-aligned)

@Test func hengePrimaryMatchesCoreForOperationIdDespitePathTypo() {
    let rowKey = EndpointRowKey(method: .get, path: "/api/items")
    let overrides = [
        MockOverride(
            name: "listItems",
            path: "/api/wrong-path",
            method: .get,
            statusCode: 200,
            exampleId: "alt",
            isEnabled: true
        ),
        MockOverride(
            name: "listItems",
            path: "/api/items",
            method: .get,
            statusCode: 200,
            exampleId: nil,
            isEnabled: true
        ),
    ]
    let hengePrimary = OverrideListQueries.primaryEnabledOverride(
        for: rowKey,
        operationId: "listItems",
        pathPrefix: "/api",
        in: overrides
    )
    let corePrimary = MockOverrideRequestMatching.primaryEnabledOverrideForOperation(
        in: overrides,
        method: rowKey.method,
        operationPath: rowKey.path,
        operationID: "listItems",
        pathPrefix: "/api"
    )
    #expect(hengePrimary == corePrimary)
    #expect(hengePrimary?.path == "/api/items")
    #expect(hengePrimary?.exampleId == nil)
}

@Test func hengeEnabledOverridesForOperationMatchesCoreOrdering() {
    let rowKey = EndpointRowKey(method: .get, path: "/api/items")
    let overrides = [
        MockOverride(path: "/api/zebra", method: .get, statusCode: 500, isEnabled: true),
        MockOverride(path: "/api/apple", method: .get, statusCode: 200, isEnabled: true),
        MockOverride(path: "/api/items", method: .get, statusCode: 404, isEnabled: true),
    ]
    let hengeList = OverrideListQueries.enabledOverridesForOperation(
        rowKey: rowKey,
        operationId: nil,
        pathPrefix: "/api",
        in: overrides
    )
    let coreList = MockOverrideRequestMatching.matchingEnabledOverridesForOperation(
        in: overrides,
        method: rowKey.method,
        operationPath: rowKey.path,
        operationID: nil,
        pathPrefix: "/api"
    )
    #expect(hengeList == coreList)
    #expect(hengeList.map { $0.path } == ["/api/items"])
}

@Test func specResponseListIndexForPrimaryBadgeDisambiguatesDuplicateStatusAndExample() {
    let endpoint = FakeSpecEndpoint(
        path: "/p",
        method: .get,
        operationId: "op",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"a\":1}", exampleId: nil, summary: nil, description: nil),
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{\"b\":2}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let primary = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"b\":2}",
        contentType: "application/json"
    )
    let idx = OverrideListQueries.specResponseListIndexForPrimaryBadge(primary: primary, endpoint: endpoint)
    #expect(idx == 1)
}

// MARK: - Spec template vs chip selection

@Test func responseChipSpecWinsWhenDisabledRowShowsTemplateBodyWithoutNumberedPin() {
    let specBody = "{\"message\":\"Hello from API\"}"
    let prettyBody =
        """
        {
          "message" : "Hello from API"
        }
        """
    let endpoint = FakeSpecEndpoint(
        path: "/api/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(
                statusCode: 200,
                contentType: "application/json",
                body: specBody,
                exampleId: nil,
                summary: nil,
                description: nil
            ),
        ]
    )
    let stored = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: nil,
        contentType: nil
    )
    let mock = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: prettyBody,
        contentType: "application/json"
    )
    let item = SpecEndpointItem(endpoint)
    let options = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [stored],
        pathPrefix: "/api"
    )
    let specOpt = options.first { $0.isSpec }!
    let row200 = options.first { $0.statusCode == 200 && !$0.isSpec }!
    // No enabled mock + template matches spec row → highlight **Spec** (sidebar “Spec” aligns with detail).
    #expect(ResponseChips.chipIsSelected(option: specOpt, mock: mock, endpoint: endpoint))
    #expect(ResponseChips.chipIsSelected(option: row200, mock: mock, endpoint: endpoint) == false)
}

@Test func responseChip200WinsWhenNumberedChipPinnedAndTemplateBodyMatches() {
    let specBody = "{\"message\":\"Hello from API\"}"
    let endpoint = FakeSpecEndpoint(
        path: "/api/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(
                statusCode: 200,
                contentType: "application/json",
                body: specBody,
                exampleId: nil,
                summary: nil,
                description: nil
            ),
        ]
    )
    let mock = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: specBody,
        contentType: "application/json"
    )
    let item = SpecEndpointItem(endpoint)
    let options = ResponseChips.buildChipOptions(
        mock: mock,
        endpointItem: item,
        endpoint: endpoint,
        overrides: [],
        pathPrefix: "/api"
    )
    let specOpt = options.first { $0.isSpec }!
    let row200 = options.first { $0.statusCode == 200 && !$0.isSpec }!
    #expect(
        ResponseChips.chipIsSelected(
            option: specOpt,
            mock: mock,
            endpoint: endpoint,
            pinnedNumberedResponseChip: true
        ) == false
    )
    #expect(
        ResponseChips.chipIsSelected(
            option: row200,
            mock: mock,
            endpoint: endpoint,
            pinnedNumberedResponseChip: true
        )
    )
}

@Test func savePayloadSpecOnlyWhenDraftShowsTemplateJson() {
    let specBody = "{\"message\":\"Hello from API\"}"
    let endpoint = FakeSpecEndpoint(
        path: "/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(
                statusCode: 200,
                contentType: "application/json",
                body: specBody,
                exampleId: nil,
                summary: nil,
                description: nil
            ),
        ]
    )
    let mock = MockOverride(
        name: "getGreeting",
        path: "/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: specBody,
        contentType: "application/json"
    )
    let built = SavePayload.buildApplyPrimary(mock: mock, endpoint: endpoint)
    #expect(built.isEnabled == false)
    #expect(built.body == nil)
}

/// Stored row is **off** but the draft matches the OpenAPI 200 template — without pin, **Save** uses Spec-only disable; with **numbered chip** pin, **Save** must **enable** (user chose **200 OK**, not **Spec**).
@Test func savePayloadWhenNumberedChipPinnedPromotesDisabledStoredRow() {
    let specBody = "{\"message\":\"Hello from API\"}"
    let endpoint = FakeSpecEndpoint(
        path: "/greet",
        method: .get,
        operationId: "getGreeting",
        responseList: [
            FakeSpecResponse(
                statusCode: 200,
                contentType: "application/json",
                body: specBody,
                exampleId: nil,
                summary: nil,
                description: nil
            ),
        ]
    )
    let mock = MockOverride(
        name: "getGreeting",
        path: "/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: false,
        body: specBody,
        contentType: "application/json"
    )
    #expect(OverrideListQueries.draftRepresentsSpecOnlyRowForSave(mock: mock, endpoint: endpoint))
    let built = SavePayload.build(mock: mock, endpoint: endpoint, pinnedNumberedResponseChip: true)
    #expect(built.isEnabled == true)
    #expect(built.statusCode == 200)
    #expect(built.exampleId == nil)
    #expect(built.body == specBody)
    #expect(built.contentType == "application/json")
}

@Test func hasMultipleEnabledOverridesForOperationDetectsTwoOnSameOperation() {
    let endpoint = FakeSpecEndpoint(
        path: "/api/pets",
        method: .get,
        operationId: "listPets",
        responseList: [FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil)]
    )
    let item = SpecEndpointItem(endpoint)
    let a = MockOverride(
        name: "listPets",
        path: "/api/pets",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    let b = MockOverride(
        name: "listPets",
        path: "/api/pets",
        method: .get,
        statusCode: 503,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    #expect(
        OverrideListQueries.hasMultipleEnabledOverridesForOperation(
            rowKey: item.rowKey,
            operationId: endpoint.operationId,
            pathPrefix: "/api",
            in: [a, b]
        )
    )
    #expect(
        !OverrideListQueries.hasMultipleEnabledOverridesForOperation(
            rowKey: item.rowKey,
            operationId: endpoint.operationId,
            pathPrefix: "/api",
            in: [a]
        )
    )
}

// MARK: - Exclusive enabled row (configure)

@Test func peerShouldDisableWhenDifferentStatusSameOperation() {
    let saved = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    let peer = MockOverride(
        name: "getGreeting",
        path: "/api/greet",
        method: .get,
        statusCode: 503,
        exampleId: "105e2d2c",
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    #expect(
        OverrideListQueries.peerShouldBeDisabledWhenSavingEnabledRow(
            saved: saved,
            peer: peer,
            pathPrefix: "/api"
        )
    )
}

@Test func peerShouldDisableWhenSameStatusDifferentExampleId() {
    let saved = MockOverride(
        name: "op",
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: "alpha",
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    let peer = MockOverride(
        name: "op",
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: "beta",
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    #expect(
        OverrideListQueries.peerShouldBeDisabledWhenSavingEnabledRow(
            saved: saved,
            peer: peer,
            pathPrefix: "/api"
        )
    )
}

@Test func peerShouldNotDisableSameIdentityRow() {
    let row = MockOverride(
        name: "op",
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    #expect(
        !OverrideListQueries.peerShouldBeDisabledWhenSavingEnabledRow(
            saved: row,
            peer: row,
            pathPrefix: "/api"
        )
    )
}

@Test func peerShouldNotDisableWhenPeerOff() {
    let saved = MockOverride(
        name: "op",
        path: "/api/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{}",
        contentType: "application/json"
    )
    let peer = MockOverride(
        name: "op",
        path: "/api/p",
        method: .get,
        statusCode: 503,
        exampleId: nil,
        isEnabled: false,
        body: "{}",
        contentType: "application/json"
    )
    #expect(
        !OverrideListQueries.peerShouldBeDisabledWhenSavingEnabledRow(
            saved: saved,
            peer: peer,
            pathPrefix: "/api"
        )
    )
}

// MARK: - Persistable mock configuration / server diff (Not saved)

@Test func persistableMockConfigurationEqualTreatsJSONWhitespaceAsSame() {
    let a = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"x\":1}",
        contentType: "application/json"
    )
    let b = MockOverride(
        name: "op",
        path: "/p",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\n  \"x\" : 1\n}",
        contentType: "application/json"
    )
    #expect(OverrideListQueries.persistableMockConfigurationEqual(a, b))
}

@Test func persistableMockDiffersFromServerFalseWhenDirtyButMatchesStoredSnapshot() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "listPets",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let stored = MockOverride(
        name: "listPets",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"a\":1}",
        contentType: "application/json"
    )
    let draft = OverrideDetailDraft(
        mock: MockOverride(
            name: "listPets",
            path: "/pets",
            method: .get,
            statusCode: 200,
            exampleId: nil,
            isEnabled: true,
            body: "{\"a\": 1}",
            contentType: "application/json"
        ),
        validationMessage: nil,
        isDirty: true
    )
    #expect(!draft.persistableMockDiffersFromServer(overrides: [stored], endpoints: [endpoint], pathPrefix: "/api"))
}

@Test func persistableMockDiffersFromServerTrueWhenBodyDiffersFromStored() {
    let endpoint = FakeSpecEndpoint(
        path: "/pets",
        method: .get,
        operationId: "listPets",
        responseList: [
            FakeSpecResponse(statusCode: 200, contentType: "application/json", body: "{}", exampleId: nil, summary: nil, description: nil),
        ]
    )
    let stored = MockOverride(
        name: "listPets",
        path: "/pets",
        method: .get,
        statusCode: 200,
        exampleId: nil,
        isEnabled: true,
        body: "{\"server\":true}",
        contentType: "application/json"
    )
    let draft = OverrideDetailDraft(
        mock: MockOverride(
            name: "listPets",
            path: "/pets",
            method: .get,
            statusCode: 200,
            exampleId: nil,
            isEnabled: true,
            body: "{\"client\":true}",
            contentType: "application/json"
        ),
        validationMessage: nil,
        isDirty: true
    )
    #expect(draft.persistableMockDiffersFromServer(overrides: [stored], endpoints: [endpoint], pathPrefix: "/api"))
}
