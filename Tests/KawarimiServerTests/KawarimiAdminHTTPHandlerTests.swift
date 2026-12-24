import Foundation
import HTTPTypes
import KawarimiCore
import Testing

@testable import KawarimiServer

@Suite("KawarimiAdminHTTPHandler")
struct KawarimiAdminHTTPHandlerTests {
    private func makeStore(pathPrefix: String = "/api") throws -> (KawarimiConfigStore, URL) {
        let configURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        try Data("{\"overrides\":[]}".utf8).write(to: configURL)
        let store = try KawarimiConfigStore(configPath: configURL.path, pathPrefix: pathPrefix)
        return (store, configURL)
    }

    private func adminRequest(
        path: String,
        method: HTTPRequest.Method = .get
    ) -> HTTPRequest {
        HTTPRequest(method: method, scheme: "https", authority: "example.com", path: path)
    }

    @Test func unknownAdminSegmentReturnsNil() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/unknown", method: .get)
        let result = try await handler.handle(request: request, body: nil)
        #expect(result == nil)
    }

    @Test func managementLikePathWithWrongPrefixReturnsNil() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/wrong/__kawarimi/status", method: .get)
        let result = try await handler.handle(request: request, body: nil)
        #expect(result == nil)
    }

    @Test func nonAdminPathReturnsNil() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/greet", method: .get)
        let result = try await handler.handle(request: request, body: nil)
        #expect(result == nil)
    }

    @Test func statusReturnsOverridesJSON() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        try await store.configure(
            MockOverride(
                path: "/api/widgets",
                method: .get,
                statusCode: 200,
                body: "{\"ok\":true}",
                contentType: "application/json"
            )
        )

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/status", method: .get)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: nil))
        #expect(response.status.code == 200)
        #expect(response.headerFields[.contentType] == KawarimiAdminHeaders.jsonContentType)
        let body = try #require(bodyData)
        let overrides = try JSONDecoder().decode([MockOverride].self, from: body)
        #expect(overrides.count == 1)
        #expect(overrides[0].path == "/api/widgets")
    }

    @Test func configureSuccess() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let configureBody = Data(
            """
            {"path":"/api/widgets","method":"GET","statusCode":201,"isEnabled":true}
            """.utf8
        )
        let request = adminRequest(path: "/api/__kawarimi/configure", method: .post)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: configureBody))
        #expect(response.status.code == 200)
        let overrides = try JSONDecoder().decode([MockOverride].self, from: try #require(bodyData))
        #expect(overrides.count == 1)
        #expect(overrides[0].statusCode == 201)
    }

    @Test func configureRejectsInvalidJSON() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/configure", method: .post)
        let (response, bodyData) = try #require(
            try await handler.handle(request: request, body: Data("{not json}".utf8))
        )
        #expect(response.status.code == 400)
        let text = String(data: try #require(bodyData), encoding: .utf8) ?? ""
        #expect(text.contains("Invalid JSON body"))
    }

    @Test func configureRejectsOversizedBody() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let oversized = String(repeating: "x", count: MockOverride.maxBodyLength + 1)
        let configureBody = Data(
            """
            {"path":"/api/widgets","method":"GET","statusCode":200,"isEnabled":true,\
            "body":"\(oversized)","contentType":"application/json"}
            """.utf8
        )
        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/configure", method: .post)
        let (response, _) = try #require(try await handler.handle(request: request, body: configureBody))
        #expect(response.status.code == 413)
    }

    @Test func removeSuccess() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        try await store.configure(
            MockOverride(
                path: "/api/widgets",
                method: .get,
                statusCode: 200,
                isEnabled: true
            )
        )

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let removeBody = Data(
            """
            {"path":"/api/widgets","method":"GET","statusCode":200,"isEnabled":true}
            """.utf8
        )
        let request = adminRequest(path: "/api/__kawarimi/remove", method: .post)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: removeBody))
        #expect(response.status.code == 200)
        let overrides = try JSONDecoder().decode([MockOverride].self, from: try #require(bodyData))
        #expect(overrides.isEmpty)
    }

    @Test(arguments: ["configure", "remove", "reset"])
    func mutationPersistFailureReturnsPlainText500(segment: String) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kawarimi-admin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try KawarimiConfigStore(
            configPath: dir.appendingPathComponent("kawarimi.json").path,
            pathPrefix: "/api"
        )
        try await store.configure(MockOverride(path: "/api/widgets", method: .get, statusCode: 200))
        let saved = await store.overrides()
        try FileManager.default.removeItem(at: dir)

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/\(segment)", method: .post)
        let body = try JSONEncoder().encode(try #require(saved.first))
        let (response, _) = try #require(try await handler.handle(request: request, body: body))
        #expect(response.status.code == 500)
        #expect(response.headerFields[.contentType] == "text/plain")
        #expect(await store.overrides() == saved)
    }

    @Test func reloadSetsHeader() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data("{}".utf8) })
        let request = adminRequest(path: "/api/__kawarimi/reload", method: .post)
        let (response, _) = try #require(try await handler.handle(request: request, body: nil))
        #expect(response.status.code == 200)
        #expect(
            response.headerFields[KawarimiAdminHeaders.reloadOutcomeField] == "unchanged"
        )
    }

    @Test func specReturnsInjectedWireData() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let wire = Data("{\"meta\":{\"apiPathPrefix\":\"/api\"}}".utf8)
        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { wire })
        let request = adminRequest(path: "/api/__kawarimi/spec", method: .get)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: nil))
        #expect(response.status.code == 200)
        #expect(bodyData == wire)
    }

    @Test func scenariosReturnsEmptyArrayWhenNoScenariosFile() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data() })
        let request = adminRequest(path: "/api/__kawarimi/scenarios", method: .get)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: nil))
        #expect(response.status.code == 200)
        #expect(response.headerFields[.contentType] == KawarimiAdminHeaders.jsonContentType)
        let scenarios = try JSONDecoder().decode([KawarimiScenario].self, from: try #require(bodyData))
        #expect(scenarios.isEmpty)
    }

    @Test func scenariosReturnsLoadedScenarios() async throws {
        let configURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        let scenariosURL = configURL.deletingLastPathComponent()
            .appendingPathComponent(UUID().uuidString + "-scenarios.json")
        try Data("{\"overrides\":[]}".utf8).write(to: configURL)
        let scenariosJSON = """
        {"scenarios":[{"scenarioId":"login","initial":"step1","cases":[{"kawarimiId":"step1","rowId":"00000000-0000-0000-0000-000000000001","endpoint":{"method":"POST","path":"/api/login"}}]}]}
        """
        try Data(scenariosJSON.utf8).write(to: scenariosURL)
        defer {
            try? FileManager.default.removeItem(at: configURL)
            try? FileManager.default.removeItem(at: scenariosURL)
        }

        let store = try KawarimiConfigStore(
            configPath: configURL.path,
            pathPrefix: "/api",
            scenariosPath: scenariosURL.path
        )
        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data() })
        let request = adminRequest(path: "/api/__kawarimi/scenarios", method: .get)
        let (response, bodyData) = try #require(try await handler.handle(request: request, body: nil))
        #expect(response.status.code == 200)
        let scenarios = try JSONDecoder().decode([KawarimiScenario].self, from: try #require(bodyData))
        #expect(scenarios.count == 1)
        #expect(scenarios[0].scenarioId == "login")
        #expect(scenarios[0].cases.count == 1)
        #expect(scenarios[0].cases[0].kawarimiId == "step1")
    }

    @Test func scenariosRouteDoesNotMatchWrongMethod() async throws {
        let (store, configURL) = try makeStore()
        defer { try? FileManager.default.removeItem(at: configURL) }

        let handler = KawarimiAdminHTTPHandler(store: store, specWireData: { Data() })
        let request = adminRequest(path: "/api/__kawarimi/scenarios", method: .post)
        let result = try await handler.handle(request: request, body: nil)
        #expect(result == nil)
    }
}
