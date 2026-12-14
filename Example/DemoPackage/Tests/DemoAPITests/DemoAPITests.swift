import DemoAPI
import Foundation
import KawarimiCore
import KawarimiStub
import Testing

@Test func kawarimiHandlerDefaultStubMatchesOpenAPIExample() async throws {
    let handler = KawarimiHandler()
    let response = try await handler.getGreeting(.init())
    switch response {
    case .ok(let ok):
        if case .json(let body) = ok.body {
            #expect(body.message == "Hello from API")
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .ok but got \(response)")
    }
}

@Test func kawarimiHandlerOnClosureOverridesResponse() async throws {
    var handler = KawarimiHandler()
    handler.onGetGreeting = { _ in
        .ok(.init(body: .json(.init(message: "Witness override"))))
    }
    let response = try await handler.getGreeting(.init())
    switch response {
    case .ok(let ok):
        if case .json(let body) = ok.body {
            #expect(body.message == "Witness override")
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .ok but got \(response)")
    }
}

@Test func clientWithKawarimiReturnsOk() async throws {
    let serverURL = URL(string: "http://localhost/api")!
    let client = Client(serverURL: serverURL, transport: Kawarimi())
    let response = try await client.getGreeting(.init())

    switch response {
    case .ok(let ok):
        if case .json(let body) = ok.body {
            #expect(body.message == "Hello from API", "Kawarimi mock should return openapi example")
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .ok but got \(response)")
    }
}

@Test func clientWithKawarimiCreateItemReturnsCreated() async throws {
    let serverURL = URL(string: "http://localhost/api")!
    let client = Client(serverURL: serverURL, transport: Kawarimi())
    let response = try await client.createItem(.init(body: .json(.init(name: "Widget"))))

    switch response {
    case .created(let created):
        if case .json(let body) = created.body {
            #expect(!body.id.isEmpty)
            #expect(!body.name.isEmpty)
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .created but got \(response)")
    }
}

@Test func kawarimiHandlerCreateItemDefaultStubDecodes() async throws {
    let handler = KawarimiHandler()
    let response = try await handler.createItem(.init(body: .json(.init(name: "FromHandler"))))
    switch response {
    case .created(let created):
        if case .json(let body) = created.body {
            #expect(!body.id.isEmpty)
            #expect(!body.name.isEmpty)
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .created but got \(response)")
    }
}

@Test func typedOverridesWorkWithInMemoryStoreAndJSONExport() async throws {
    let override = try KawarimiSpec.Overrides.getGreetingOk(
        body: .init(message: "Typed Swift Override")
    )
    let store = try KawarimiConfigStore(
        overrides: [override],
        pathPrefix: KawarimiSpec.meta.apiPathPrefix
    )
    let stub = KawarimiStubMiddleware(
        store: store,
        responseMap: KawarimiSpec.responseMap,
        endpoints: KawarimiSpec.endpoints
    )
    let serverURL = URL(string: "http://localhost/api")!
    let client = Client(serverURL: serverURL, transport: Kawarimi(), middlewares: [stub])
    let response = try await client.getGreeting(.init())

    switch response {
    case .ok(let ok):
        if case .json(let body) = ok.body {
            #expect(body.message == "Typed Swift Override")
        } else {
            Issue.record("response body is not .json")
        }
    default:
        Issue.record("expected .ok but got \(response)")
    }

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("demo-typed-export-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let configURL = dir.appendingPathComponent("kawarimi.json")
    let config = KawarimiConfig(overrides: [override])
    #expect(try config.write(to: configURL) == true)
    #expect(try config.write(to: configURL) == false)

    let reloadedStore = try KawarimiConfigStore(configURL: configURL, persistence: .memoryOnly)
    let loaded = await reloadedStore.overrides()
    #expect(loaded.count == 1)
    #expect(loaded[0].statusCode == 200)
}
