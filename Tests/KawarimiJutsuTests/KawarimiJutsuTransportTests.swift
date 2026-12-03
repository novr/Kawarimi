import Foundation
import KawarimiJutsu
import Testing

@Test func kawarimiTransportUsesCreatedStatusFor201JsonResponse() throws {
    guard let url = KawarimiJutsuTestSupport.fixtureURL(name: "openapi", extension: "yaml") else {
        Issue.record("openapi.yaml not found")
        return
    }
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let transport = KawarimiJutsu.generateSwiftSource(document: document)

    #expect(transportResponseStatusSwiftName(operationId: "createItem", in: transport) == "created")
    #expect(transportResponseStatusSwiftName(operationId: "getGreeting", in: transport) == "ok")

    let json = try #require(transportMockBodyJSONString(operationId: "createItem", in: transport))
    #expect(json != "{}")
    try assertJSONDecoderAcceptsMockBody(json)
    try KawarimiJutsuTestSupport.expectGoldenJSON(operationId: "createItem", actual: json)
    let decoded = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    #expect(decoded["id"] == "")
    #expect(decoded["name"] == "")

    let spec = KawarimiJutsu.generateKawarimiSpecSource(document: document)
    let specJSON = try #require(mockResponseBodyJSONString(operationId: "createItem", in: spec))
    try KawarimiJutsuTestSupport.expectNormalizedJSONEqual(json, specJSON)
}

@Test func kawarimiTransportUsesNoContentFor204Response() throws {
    guard let url = KawarimiJutsuTestSupport.fixtureURL(name: "openapi", extension: "yaml") else {
        Issue.record("openapi.yaml not found")
        return
    }
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let transport = KawarimiJutsu.generateSwiftSource(document: document)

    #expect(transportResponseStatusSwiftName(operationId: "deleteItem", in: transport) == "noContent")
    #expect(transportMockBodyJSONString(operationId: "deleteItem", in: transport) == nil)
    let deleteCase = try #require(transport.range(of: "case \"deleteItem\":"))
    let slice = transport[deleteCase.lowerBound...]
    #expect(slice.contains("HTTPResponse(status: .noContent)"))
    #expect(slice.contains("nil)"))
}

@Test func kawarimiTransportResolvesReferencedJSONMediaType() throws {
    let url = try #require(
        KawarimiJutsuTestSupport.fixtureURL(name: "openapi-media-type-ref", extension: "yaml")
    )
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let transport = KawarimiJutsu.generateSwiftSource(document: document)
    let json = try #require(transportMockBodyJSONString(operationId: "getItem", in: transport))
    let decoded = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))

    #expect(decoded["id"] == "")
}

@Test func kawarimiSpecResolvesReferencedRequestMediaType() throws {
    let url = try #require(
        KawarimiJutsuTestSupport.fixtureURL(name: "openapi-media-type-ref", extension: "yaml")
    )
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let spec = KawarimiJutsu.generateKawarimiSpecSource(document: document)
    let json = try #require(mockRequestBodyJSONString(operationId: "createItem", in: spec))
    let decoded = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))

    #expect(decoded["name"] == "")
}

@Test func unresolvedMediaTypeReferenceWarnsOnceAndFallsBack() throws {
    let url = try #require(
        KawarimiJutsuTestSupport.fixtureURL(name: "openapi-media-type-unresolved", extension: "yaml")
    )
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let collector = KawarimiGenerationWarningCollector()
    let transport = KawarimiJutsu.generateSwiftSource(document: document, warningCollector: collector)
    _ = KawarimiJutsu.generateKawarimiSpecSource(document: document, warningCollector: collector)

    #expect(transportMockBodyJSONString(operationId: "getMissing", in: transport) == "{}")
    #expect(collector.warnings == [
        "[kawarimi] warning: unresolved media type reference 'Missing' at getMissing responses.200.content['application/json']"
    ])
}

@Test func unresolvedMediaTypeReferenceFailsHandlerGeneration() throws {
    let url = try #require(
        KawarimiJutsuTestSupport.fixtureURL(name: "openapi-media-type-unresolved", extension: "yaml")
    )
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let collector = KawarimiGenerationWarningCollector()
    do {
        _ = try KawarimiJutsu.generateKawarimiHandlerSource(
            document: document,
            handlerStubPolicy: .throw,
            warningCollector: collector
        )
        Issue.record("expected handlerGenerationUnsupported")
    } catch let error as KawarimiJutsuError {
        guard case .handlerGenerationUnsupported(let operationId, let detail) = error else {
            Issue.record("unexpected KawarimiJutsuError: \(error)")
            return
        }
        #expect(operationId == "getMissing")
        #expect(detail.contains("JSON media type reference could not be resolved"))
    }
    #expect(collector.warnings == [
        "[kawarimi] warning: unresolved media type reference 'Missing' at getMissing responses.200.content['application/json']"
    ])
}

@Test func kawarimiJutsuLoadsSpecAndGeneratesMockTransport() throws {
    guard let url = KawarimiJutsuTestSupport.fixtureURL(name: "openapi", extension: "yaml") else {
        Issue.record("openapi.yaml not found in test resources")
        return
    }
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    let source = KawarimiJutsu.generateSwiftSource(document: document)

    #expect(source.contains("public struct Kawarimi"))
    #expect(source.contains("ClientTransport"))
    #expect(source.contains("case \"getGreeting\""))
    #expect(source.contains("case \"listItems\""))
    #expect(source.contains("case \"deleteItem\""))
    #expect(source.contains("HTTPResponse(status: .ok)"))
    #expect(source.contains("HTTPResponse(status: .created)"))
    #expect(source.contains("HTTPResponse(status: .noContent)"))
    #expect(source.contains("HTTPBody("))
    #expect(source.contains("message"))
    #expect(source.contains("import OpenAPIRuntime"))
    #expect(source.contains("import HTTPTypes"))
}

