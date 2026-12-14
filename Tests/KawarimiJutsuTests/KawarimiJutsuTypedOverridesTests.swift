import Foundation
import OpenAPIKit
import Testing
import Yams
@testable import KawarimiJutsu

private func loadDocumentFromYAML(_ yaml: String) throws -> OpenAPI.Document {
    try YAMLDecoder().decode(OpenAPI.Document.self, from: yaml)
}

@Test func typedOverridesOmittedByDefault() throws {
    let yaml = """
    openapi: 3.1.0
    info:
      title: Sample
      version: 1.0.0
    paths:
      /greet:
        get:
          operationId: getGreeting
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: object
                    properties:
                      message:
                        type: string
    """
    let doc = try loadDocumentFromYAML(yaml)
    let spec = KawarimiJutsu.generateKawarimiSpecSource(document: doc)
    #expect(!spec.contains("enum Overrides"))
    #expect(!spec.contains("import Foundation"))
}

@Test func typedOverridesGeneratesTypedRefInlineEmptyAndFallbackMethods() throws {
    let yaml = """
    openapi: 3.1.0
    info:
      title: Sample
      version: 1.0.0
    servers:
      - url: https://example.com/api
    paths:
      /users/{id}:
        get:
          operationId: getUser
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    $ref: '#/components/schemas/User'
            '404':
              description: Not Found
              content:
                application/json:
                  schema:
                    type: object
                    properties:
                      error:
                        type: string
            '418':
              description: Teapot
              content:
                application/json:
                  schema:
                    type: object
                    properties:
                      tea:
                        type: string
        delete:
          operationId: deleteUser
          responses:
            '204':
              description: No Content
    components:
      schemas:
        User:
          type: object
          properties:
            id:
              type: string
    """
    let doc = try loadDocumentFromYAML(yaml)
    let collector = KawarimiGenerationWarningCollector()
    let spec = KawarimiJutsu.generateKawarimiSpecSource(
        document: doc,
        accessModifier: .public,
        namingStrategy: .idiomatic,
        generateTypedOverrides: true,
        warningCollector: collector
    )

    #expect(spec.contains("public import Foundation"))
    #expect(spec.contains("public enum Overrides {"))
    // 200 $ref -> Components.Schemas.User
    #expect(spec.contains("public static func getUserOk("))
    #expect(spec.contains("body: Components.Schemas.User"))
    #expect(spec.contains("path: String = \"/api/users/{id}\""))
    #expect(spec.contains("name: String? = nil"))
    // 404 inline -> Operations.GetUser.Output.NotFound.Body.jsonPayload
    #expect(spec.contains("public static func getUserNotFound("))
    #expect(spec.contains("body: Operations.GetUser.Output.NotFound.Body.jsonPayload"))
    // 418 unknown status inline -> generic Encodable fallback + warning
    #expect(spec.contains("public static func getUserStatus418<Body: Encodable>("))
    #expect(collector.warnings.contains { $0.contains("418") && $0.contains("generic Encodable") })
    // 204 empty body -> non-throwing method without body parameter
    #expect(spec.contains("public static func deleteUserNoContent("))
    #expect(spec.contains("statusCode: 204"))
}

@Test func kawarimiGeneratorConfigFileParsesGenerateTypedOverrides() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kawarimi-cfg-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let openAPI = dir.appendingPathComponent("openapi.yaml")
    try "openapi: 3.0.3\n".write(to: openAPI, atomically: true, encoding: .utf8)
    let configURL = dir.appendingPathComponent("kawarimi-generator-config.yaml")
    try "generateTypedOverrides: true\n".write(to: configURL, atomically: true, encoding: .utf8)

    let loaded = try #require(
        try KawarimiGeneratorConfigFileYAML.loadBesideOpenAPIYAML(atPath: openAPI.path)
    )
    #expect(loaded.generateTypedOverrides == true)
    let applied = KawarimiGeneratorConfigYAML.defaults.applyingKawarimiGeneratorFile(loaded)
    #expect(applied.generateTypedOverrides == true)
}

@Test func typedOverridesHandlesNumericFormatsArraysNullableAndByteFallback() throws {
    let yaml = """
    openapi: 3.1.0
    info:
      title: Formats
      version: 1.0.0
    paths:
      /count:
        get:
          operationId: getCount
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: integer
                    format: int32
      /ratio:
        get:
          operationId: getRatio
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: number
                    format: float
      /users:
        get:
          operationId: listUsers
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: array
                    items:
                      $ref: '#/components/schemas/User'
      /blob:
        get:
          operationId: getBlob
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: string
                    format: byte
    components:
      schemas:
        User:
          type: object
          properties:
            id:
              type: string
    """
    let doc = try loadDocumentFromYAML(yaml)
    let collector = KawarimiGenerationWarningCollector()
    let spec = KawarimiJutsu.generateKawarimiSpecSource(
        document: doc,
        accessModifier: .public,
        namingStrategy: .idiomatic,
        generateTypedOverrides: true,
        warningCollector: collector
    )

    #expect(spec.contains("public static func getCountOk(\n            body: Int32,"))
    #expect(spec.contains("public static func getRatioOk(\n            body: Float,"))
    #expect(spec.contains("public static func listUsersOk(\n            body: [Components.Schemas.User],"))
    #expect(spec.contains("public static func getBlobOk<Body: Encodable>("))
    #expect(collector.warnings.contains { $0.contains("getBlob") && $0.contains("generic Encodable") })
}

@Test func typedOverridesStripsKeywordBackticksAndFallsBackOnFreeFormInlineObject() throws {
    let yaml = """
    openapi: 3.1.0
    info:
      title: EdgeCases
      version: 1.0.0
    paths:
      /default:
        get:
          operationId: default
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: object
                    properties:
                      ok:
                        type: boolean
      /freeform:
        get:
          operationId: getFreeForm
          responses:
            '200':
              description: OK
              content:
                application/json:
                  schema:
                    type: object
                    additionalProperties: true
    """
    let doc = try loadDocumentFromYAML(yaml)
    let collector = KawarimiGenerationWarningCollector()
    let spec = KawarimiJutsu.generateKawarimiSpecSource(
        document: doc,
        accessModifier: .public,
        namingStrategy: .defensive,
        generateTypedOverrides: true,
        warningCollector: collector
    )

    #expect(spec.contains("public static func _defaultOk("))
    #expect(!spec.contains("`"))
    #expect(spec.contains("public static func getFreeFormOk<Body: Encodable>("))
    #expect(collector.warnings.contains { $0.contains("getFreeForm") && $0.contains("generic Encodable") })
}
