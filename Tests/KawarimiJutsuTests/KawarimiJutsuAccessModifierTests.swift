import Foundation
import KawarimiJutsu
import Testing

private struct ImportDeclaration: Equatable {
    var access: String?
    var module: String
}

private func importDeclarations(in source: String) -> [ImportDeclaration] {
    source.split(separator: "\n").compactMap { rawLine in
        let tokens = rawLine.split(separator: " ").map(String.init)
        guard let importIndex = tokens.firstIndex(of: "import"), importIndex + 1 < tokens.count else { return nil }
        let leading = tokens[..<importIndex].filter { !$0.hasPrefix("@") }
        guard leading.count <= 1 else { return nil }
        return ImportDeclaration(access: leading.first, module: tokens[importIndex + 1])
    }
}

private struct GeneratedSources {
    var transport: String
    var handler: String
    var spec: String
}

private func generateSources(accessModifier: KawarimiAccessModifier) throws -> GeneratedSources {
    let url = try #require(KawarimiJutsuTestSupport.fixtureURL(name: "openapi", extension: "yaml"))
    let document = try KawarimiJutsu.loadOpenAPISpec(path: url.path())
    return GeneratedSources(
        transport: KawarimiJutsu.generateSwiftSource(document: document, accessModifier: accessModifier),
        handler: try KawarimiJutsu.generateKawarimiHandlerSource(document: document, accessModifier: accessModifier).source,
        spec: KawarimiJutsu.generateKawarimiSpecSource(document: document, accessModifier: accessModifier)
    )
}

@Test(arguments: KawarimiAccessModifier.allCases)
func generatedImportsFollowGeneratorImportAccessLevel(accessModifier: KawarimiAccessModifier) throws {
    let sources = try generateSources(accessModifier: accessModifier)
    let expectedAccess: String? = accessModifier == .internal ? nil : accessModifier.rawValue
    let transport = importDeclarations(in: sources.transport)
    let handler = importDeclarations(in: sources.handler)
    let spec = importDeclarations(in: sources.spec)

    #expect(transport.contains(ImportDeclaration(access: expectedAccess, module: "Foundation")))
    #expect(transport.contains(ImportDeclaration(access: expectedAccess, module: "OpenAPIRuntime")))
    #expect(handler.contains(ImportDeclaration(access: expectedAccess, module: "Foundation")))
    #expect(spec.contains(ImportDeclaration(access: expectedAccess, module: "KawarimiCore")))

    for imports in [transport, handler, spec] {
        #expect(imports.contains(ImportDeclaration(access: nil, module: "HTTPTypes")))
    }
}

@Test(arguments: KawarimiAccessModifier.allCases)
func generatedTopLevelDeclarationsUseConfiguredAccessModifier(accessModifier: KawarimiAccessModifier) throws {
    let sources = try generateSources(accessModifier: accessModifier)
    let keyword = accessModifier.rawValue

    #expect(sources.transport.contains("\(keyword) struct Kawarimi: ClientTransport"))
    #expect(sources.handler.contains("\(keyword) struct KawarimiHandler: APIProtocol"))
    #expect(sources.spec.contains("\(keyword) enum KawarimiSpec"))

    if accessModifier != .public {
        for source in [sources.transport, sources.handler, sources.spec] {
            #expect(!source.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("public ") })
        }
    }
}
