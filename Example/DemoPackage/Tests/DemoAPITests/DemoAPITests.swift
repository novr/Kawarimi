import DemoAPI
import Foundation
import KawarimiClient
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

@Test func typedScenarioRunsTwoStepsAndExportsJSON() async throws {
    let casual = try KawarimiSpec.Overrides.getGreetingOk(body: .init(message: "Casual"))
    let formal = try KawarimiSpec.Overrides.getGreetingOk(body: .init(message: "Formal"))
    let bundle = try KawarimiScenarioBundle.sequence(
        scenarioId: "greet",
        steps: [
            .init(kawarimiId: "success", override: casual),
            .init(kawarimiId: "formal", override: formal),
        ],
        pathPrefix: KawarimiSpec.meta.apiPathPrefix
    )
    let store = try KawarimiConfigStore(
        overrides: bundle.overrides,
        scenarios: bundle.scenarios,
        pathPrefix: KawarimiSpec.meta.apiPathPrefix
    )
    let stub = KawarimiStubMiddleware(
        store: store,
        responseMap: KawarimiSpec.responseMap,
        endpoints: KawarimiSpec.endpoints
    )
    let orchestration = KawarimiClientOrchestrationMiddleware(scenarioIdProvider: { _ in "greet" })
    let client = Client(
        serverURL: URL(string: "http://localhost/api")!,
        transport: Kawarimi(),
        middlewares: [orchestration, stub]
    )

    let first = try greetingMessage(try await client.getGreeting(.init()))
    let second = try greetingMessage(try await client.getGreeting(.init()))
    #expect(first == "Casual")
    #expect(second == "Formal")

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("demo-typed-scenario-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let configURL = dir.appendingPathComponent("kawarimi.json")
    let scenariosURL = dir.appendingPathComponent("kawarimi-scenarios.json")
    let written = try bundle.write(configURL: configURL, scenariosURL: scenariosURL)
    let rewritten = try bundle.write(configURL: configURL, scenariosURL: scenariosURL)
    #expect(written.configWritten)
    #expect(written.scenariosWritten)
    #expect(!rewritten.configWritten)
    #expect(!rewritten.scenariosWritten)
    #expect(
        KawarimiScenarioFileValidation.validate(
            configPath: configURL.path,
            scenariosPath: scenariosURL.path,
            requireScenariosFile: true
        ) == .success
    )
    let reloaded = try KawarimiConfigStore(
        configURL: configURL,
        pathPrefix: KawarimiSpec.meta.apiPathPrefix,
        scenariosURL: scenariosURL,
        persistence: .memoryOnly
    )
    #expect(await reloaded.scenarios().count == 1)
}

private func greetingMessage(_ output: Operations.getGreeting.Output) throws -> String {
    switch output {
    case .ok(let ok):
        guard case .json(let body) = ok.body else {
            throw ScenarioDemoError.unexpectedBody
        }
        return body.message
    default:
        throw ScenarioDemoError.unexpectedBody
    }
}

private enum ScenarioDemoError: Error {
    case unexpectedBody
}
