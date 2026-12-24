import Foundation
import KawarimiCore
import Testing

@Suite("KawarimiConfigStore reload")
struct KawarimiConfigStoreReloadTests {
    private func tempConfigURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    }

    private func writeConfig(at url: URL, overrides: [MockOverride]) throws {
        let data = try JSONEncoder().encode(KawarimiConfig(overrides: overrides))
        try data.write(to: url, options: .atomic)
    }

    @Test func reloadFromDisk_appliesExternalEdit() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        let onDisk = [
            MockOverride(
                path: "/pets",
                method: .get,
                statusCode: 200,
                body: "{\"from\":\"disk\"}",
                contentType: "application/json"
            ),
        ]
        try writeConfig(at: url, overrides: onDisk)
        let result = await store.reloadFromDisk()
        #expect(result == .applied)
        #expect(await store.overrides() == onDisk)
    }

    @Test func reloadFromDisk_unchanged_afterPersist() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        let override = MockOverride(
            path: "/pets",
            method: .get,
            statusCode: 200,
            body: "{\"persisted\":true}",
            contentType: "application/json"
        )
        try await store.configure(override)
        let result = await store.reloadFromDisk()
        #expect(result == .unchanged)
        #expect(await store.overrides().count == 1)
    }

    @Test func configure_alignsPrefixOnSegmentBoundaryOnly() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path, pathPrefix: "/api")
        // `/apixyz` shares a substring with `/api` but is not under it: it must be aligned.
        try await store.configure(
            MockOverride(path: "/apixyz", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
        )
        // A path already under the prefix must be left untouched (no double-prefixing).
        try await store.configure(
            MockOverride(path: "/api/greet", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
        )
        let overrides = await store.overrides()
        #expect(overrides.contains { $0.path == "/api/apixyz" && $0.method == .get })
        #expect(overrides.contains { $0.path == "/api/greet" && $0.method == .get })
        #expect(!overrides.contains { $0.path == "/apixyz" })
    }

    @Test func reloadFromDisk_lastWriteWins_configureAfterReload() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        try writeConfig(
            at: url,
            overrides: [
                MockOverride(path: "/a", method: .get, statusCode: 200, body: "{}", contentType: "application/json"),
            ]
        )
        _ = await store.reloadFromDisk()
        let viaAPI = MockOverride(
            path: "/b",
            method: .post,
            statusCode: 201,
            body: "{\"api\":true}",
            contentType: "application/json"
        )
        try await store.configure(viaAPI)
        let overrides = await store.overrides()
        #expect(overrides.contains { $0.path.hasSuffix("/b") || $0.path == "/b" })
    }

    @Test func reloadFromDisk_lastWriteWins_reloadAfterConfigure() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        try await store.configure(
            MockOverride(
                path: "/pets",
                method: .get,
                statusCode: 200,
                body: "{\"api\":true}",
                contentType: "application/json"
            )
        )
        let fromDisk = [
            MockOverride(
                path: "/pets",
                method: .get,
                statusCode: 200,
                body: "{\"disk\":true}",
                contentType: "application/json"
            ),
        ]
        try writeConfig(at: url, overrides: fromDisk)
        let result = await store.reloadFromDisk()
        #expect(result == .applied)
        #expect(await store.overrides() == fromDisk)
    }

    @Test func reloadFromDisk_invalidJSON_clearsToEmpty() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        try await store.configure(
            MockOverride(path: "/x", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
        )
        try "not json".write(to: url, atomically: true, encoding: .utf8)
        let result = await store.reloadFromDisk()
        #expect(result == .applied)
        #expect(await store.overrides().isEmpty)
    }

    @Test func reloadFromDisk_invalidJSON_unchangedWhenAlreadyEmpty() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        #expect(await store.overrides().isEmpty)
        try "not json".write(to: url, atomically: true, encoding: .utf8)
        let result = await store.reloadFromDisk()
        #expect(result == .unchanged)
        #expect(await store.overrides().isEmpty)
    }

    @Test func reloadFromDisk_missingFile_clearsOverrides() async throws {
        let url = tempConfigURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try KawarimiConfigStore(configPath: url.path)
        try await store.configure(
            MockOverride(path: "/pets", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
        )
        try FileManager.default.removeItem(at: url)
        let result = await store.reloadFromDisk()
        #expect(result == .applied)
        #expect(await store.overrides().isEmpty)
    }

    @Test func configure_persistFailure_doesNotMutateCachedOverrides() async throws {
        let missingDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kawarimi-missing-\(UUID().uuidString)", isDirectory: true)
        let configURL = missingDir.appendingPathComponent("kawarimi.json")
        let store = try KawarimiConfigStore(configPath: configURL.path)

        await #expect(throws: Error.self) {
            try await store.configure(
                MockOverride(path: "/pets", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
            )
        }
        #expect(await store.overrides().isEmpty)
    }

    @Test func updateRemoveAndReset_persistFailure_doNotMutateCachedOverrides() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kawarimi-rollback-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let configURL = dir.appendingPathComponent("kawarimi.json")
        let store = try KawarimiConfigStore(configPath: configURL.path)
        let seed = MockOverride(path: "/pets", method: .get, statusCode: 200, body: "{}", contentType: "application/json")
        try await store.configure(seed)
        let saved = await store.overrides()
        #expect(saved.count == 1)

        try FileManager.default.removeItem(at: dir)

        var edited = saved[0]
        edited.body = "{\"edited\":true}"
        await #expect(throws: Error.self) {
            try await store.configure(edited)
        }
        #expect(await store.overrides() == saved)

        await #expect(throws: Error.self) {
            try await store.removeOverride(saved[0])
        }
        #expect(await store.overrides() == saved)

        await #expect(throws: Error.self) {
            try await store.reset()
        }
        #expect(await store.overrides() == saved)
    }

}
