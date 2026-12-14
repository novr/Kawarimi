import Foundation
import HTTPTypes
import KawarimiCore
import Testing

private struct TypedPayload: Codable, Equatable, Sendable {
    var message: String
    var createdAt: Date
}

@Test func mockOverrideJSONEncodesDeterministicallyWithISO8601Date() throws {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    let payload = TypedPayload(message: "hello", createdAt: date)

    let ov = try MockOverride.json(
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        body: payload,
        exampleId: "custom",
        delayMs: 250
    )

    #expect(ov.path == "/api/greet")
    #expect(ov.method == .get)
    #expect(ov.statusCode == 200)
    #expect(ov.contentType == "application/json")
    #expect(ov.exampleId == "custom")
    #expect(ov.delayMs == 250)

    let bodyString = try #require(ov.body)
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(TypedPayload.self, from: Data(bodyString.utf8))
    #expect(decoded == payload)
}

@Test func mockOverrideJSONRejectsOversizedBody() {
    struct BigPayload: Encodable {
        var text: String
    }
    let big = BigPayload(text: String(repeating: "a", count: MockOverride.maxBodyLength + 10))
    #expect(throws: KawarimiConfigStoreError.self) {
        _ = try MockOverride.json(path: "/api/big", method: .post, statusCode: 200, body: big)
    }
}

@Test func kawarimiConfigWriteIsIdempotent() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kawarimi-write-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let url = dir.appendingPathComponent("kawarimi.json")
    let override = try MockOverride.json(
        path: "/api/greet",
        method: .get,
        statusCode: 200,
        body: ["message": "hi"]
    )
    let config = KawarimiConfig(overrides: [override])

    let firstWrite = try config.write(to: url)
    #expect(firstWrite == true)
    let secondWrite = try config.write(to: url)
    #expect(secondWrite == false)

    let loaded = try JSONDecoder().decode(KawarimiConfig.self, from: Data(contentsOf: url))
    #expect(loaded.overrides == [override])
}

@Test func kawarimiConfigStoreInMemoryNormalizesAndResetsToInitial() async throws {
    let initial = try MockOverride.json(
        path: "greet",
        method: .get,
        statusCode: 200,
        body: ["message": "initial"]
    )
    let store = try KawarimiConfigStore(overrides: [initial], pathPrefix: "/api")

    #expect(store.persistence == .memoryOnly)
    let first = await store.overrides()
    #expect(first.count == 1)
    #expect(first[0].path == "/api/greet")
    #expect(first[0].rowId != nil)

    let added = try MockOverride.json(
        path: "/users",
        method: .post,
        statusCode: 201,
        body: ["id": "1"]
    )
    try await store.configure(added)
    #expect(await store.overrides().count == 2)

    #expect(await store.reloadFromDisk() == .unchanged)

    try await store.reset()
    let afterReset = await store.overrides()
    #expect(afterReset == first)
}

@Test func kawarimiConfigStoreInMemoryRejectsOversizedBody() {
    let oversized = MockOverride(
        path: "/api/big",
        method: .get,
        statusCode: 200,
        body: String(repeating: "x", count: MockOverride.maxBodyLength + 1)
    )
    #expect(throws: KawarimiConfigStoreError.self) {
        _ = try KawarimiConfigStore(overrides: [oversized])
    }
}
