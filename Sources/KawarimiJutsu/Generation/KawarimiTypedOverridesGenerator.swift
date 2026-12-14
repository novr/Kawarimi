import Foundation
import KawarimiCore
import OpenAPIKit

enum KawarimiTypedOverridesGenerator {
    static func generate(
        document: OpenAPI.Document,
        namingStrategy: KawarimiNamingStrategy,
        accessModifier: KawarimiAccessModifier,
        apiPathPrefix: String,
        warningCollector: KawarimiGenerationWarningCollector
    ) -> String {
        let accessKeyword = accessModifier.swiftKeyword
        let components = document.components
        var methods: [String] = []
        var usedMethodNames: Set<String> = []

        for route in document.routes {
            let routePath = route.path.rawValue
            let fullPath = apiPathPrefix + (routePath.hasPrefix("/") ? routePath : "/" + routePath)
            let escapedPath = escapeStringLiteral(fullPath)

            for endpoint in route.pathItem.endpoints {
                let operation = endpoint.operation
                guard let operationId = operation.operationId, !operationId.isEmpty else { continue }
                let methodUpper = endpoint.method.rawValue.uppercased()
                let methodExpr = httpMethodExpression(for: methodUpper)
                let baseMethodName = (try? namingStrategy.swiftOperationMethodName(forOperationId: operationId)) ?? operationId
                let cleanBaseMethodName = baseMethodName.trimmingCharacters(in: CharacterSet(charactersIn: "`"))
                let opTypeName = (try? namingStrategy.swiftOperationTypeName(forOperationId: operationId)) ?? operationId

                let sortedStatuses: [(Int, OpenAPI.Response)] = operation.responses.compactMap { key, ref in
                    guard case .status(code: let code) = key.value else { return nil }
                    guard let response = components[ref] else { return nil }
                    return (code, response)
                }.sorted { $0.0 < $1.0 }

                for (statusCode, response) in sortedStatuses {
                    let suffix = OpenAPIStatusCodeNaming.methodSuffix(for: statusCode)
                    let funcName = "\(cleanBaseMethodName)\(suffix)"
                    guard usedMethodNames.insert(funcName).inserted else {
                        warningCollector.add(
                            "[kawarimi] warning: skipped duplicate typed override method '\(funcName)' for \(operationId) status \(statusCode)"
                        )
                        continue
                    }

                    if response.content.isEmpty {
                        methods.append(
                            emptyBodyMethod(
                                accessKeyword: accessKeyword,
                                funcName: funcName,
                                escapedPath: escapedPath,
                                methodExpr: methodExpr,
                                statusCode: statusCode
                            )
                        )
                        continue
                    }

                    if let jsonContentEither = response.content[.json],
                       let jsonContent = components[jsonContentEither]
                    {
                        if let resolvedType = resolveJSONBodySwiftType(
                            operationTypeName: opTypeName,
                            statusCode: statusCode,
                            content: jsonContent,
                            namingStrategy: namingStrategy
                        ) {
                            methods.append(
                                typedJSONMethod(
                                    accessKeyword: accessKeyword,
                                    funcName: funcName,
                                    bodyType: resolvedType,
                                    escapedPath: escapedPath,
                                    methodExpr: methodExpr,
                                    statusCode: statusCode
                                )
                            )
                        } else {
                            warningCollector.add(
                                "[kawarimi] warning: typed override for \(operationId) status \(statusCode) falls back to generic Encodable body"
                            )
                            methods.append(
                                genericJSONMethod(
                                    accessKeyword: accessKeyword,
                                    funcName: funcName,
                                    escapedPath: escapedPath,
                                    methodExpr: methodExpr,
                                    statusCode: statusCode
                                )
                            )
                        }
                        continue
                    }

                    warningCollector.add(
                        "[kawarimi] warning: typed override for \(operationId) status \(statusCode) has no application/json content; falling back to raw String body"
                    )
                    methods.append(
                        rawStringBodyMethod(
                            accessKeyword: accessKeyword,
                            funcName: funcName,
                            escapedPath: escapedPath,
                            methodExpr: methodExpr,
                            statusCode: statusCode
                        )
                    )
                }
            }
        }

        let bodyBlock = methods.joined(separator: "\n\n")
        return """

                \(accessKeyword) enum Overrides {
            \(bodyBlock)
                }
            """
    }

    private static func resolveJSONBodySwiftType(
        operationTypeName: String,
        statusCode: Int,
        content: OpenAPI.Content,
        namingStrategy: KawarimiNamingStrategy
    ) -> String? {
        guard let schema = content.schema else { return nil }
        return resolveSchemaSwiftType(
            schema,
            operationTypeName: operationTypeName,
            statusCode: statusCode,
            namingStrategy: namingStrategy,
            isTopLevel: true
        )
    }

    private static func resolveSchemaSwiftType(
        _ schema: JSONSchema,
        operationTypeName: String,
        statusCode: Int,
        namingStrategy: KawarimiNamingStrategy,
        isTopLevel: Bool
    ) -> String? {
        let baseType: String?
        switch schema.value {
        case .reference(let ref, _):
            if let name = ref.name,
               let swiftName = try? namingStrategy.swiftSchemaTypeName(for: name)
            {
                baseType = "Components.Schemas.\(swiftName)"
            } else {
                baseType = nil
            }
        case .array(_, let arrayContext):
            if let items = arrayContext.items,
               let elementType = resolveSchemaSwiftType(
                   items,
                   operationTypeName: operationTypeName,
                   statusCode: statusCode,
                   namingStrategy: namingStrategy,
                   isTopLevel: false
               )
            {
                baseType = "[\(elementType)]"
            } else {
                baseType = nil
            }
        case .string(let core, _):
            if core.allowedValues != nil {
                if isTopLevel, let statusCase = OpenAPIStatusCodeNaming.swiftOutputCaseName(for: statusCode) {
                    baseType = "Operations.\(operationTypeName).Output.\(statusCase).Body.jsonPayload"
                } else {
                    baseType = nil
                }
            } else if case .string(let format) = schema.jsonTypeFormat {
                switch format {
                case .dateTime:
                    baseType = "Date"
                default:
                    if format.rawValue == "byte" || format.rawValue == "binary" {
                        // Requires OpenAPIRuntime types not imported by KawarimiSpec.swift.
                        baseType = nil
                    } else {
                        baseType = "String"
                    }
                }
            } else {
                baseType = "String"
            }
        case .integer:
            if case .integer(let format) = schema.jsonTypeFormat {
                switch format {
                case .int32: baseType = "Int32"
                case .int64: baseType = "Int64"
                default: baseType = "Int"
                }
            } else {
                baseType = "Int"
            }
        case .number:
            if case .number(let format) = schema.jsonTypeFormat, format == .float {
                baseType = "Float"
            } else {
                baseType = "Double"
            }
        case .boolean:
            baseType = "Bool"
        case .object(_, let objectContext):
            if !objectContext.properties.isEmpty,
               isTopLevel,
               let statusCase = OpenAPIStatusCodeNaming.swiftOutputCaseName(for: statusCode)
            {
                baseType = "Operations.\(operationTypeName).Output.\(statusCase).Body.jsonPayload"
            } else {
                baseType = nil
            }
        case .one, .any, .all:
            if isTopLevel, let statusCase = OpenAPIStatusCodeNaming.swiftOutputCaseName(for: statusCode) {
                baseType = "Operations.\(operationTypeName).Output.\(statusCase).Body.jsonPayload"
            } else {
                baseType = nil
            }
        default:
            baseType = nil
        }

        guard let resolved = baseType else { return nil }
        return schema.nullable ? "\(resolved)?" : resolved
    }

    private static func typedJSONMethod(
        accessKeyword: String,
        funcName: String,
        bodyType: String,
        escapedPath: String,
        methodExpr: String,
        statusCode: Int
    ) -> String {
        """
                \(accessKeyword) static func \(funcName)(
                    body: \(bodyType),
                    path: String = "\(escapedPath)",
                    name: String? = nil,
                    rowId: MockOverrideRowID? = nil,
                    exampleId: String? = nil,
                    isEnabled: Bool = true,
                    contentType: String = "application/json",
                    delayMs: Int? = nil,
                    failureMode: MockFailureMode? = nil,
                    encoder: JSONEncoder = MockOverride.defaultJSONEncoder()
                ) throws -> MockOverride {
                    try MockOverride.json(
                        name: name,
                        rowId: rowId,
                        path: path,
                        method: \(methodExpr),
                        statusCode: \(statusCode),
                        body: body,
                        encoder: encoder,
                        exampleId: exampleId,
                        isEnabled: isEnabled,
                        contentType: contentType,
                        delayMs: delayMs,
                        failureMode: failureMode
                    )
                }
        """
    }

    private static func genericJSONMethod(
        accessKeyword: String,
        funcName: String,
        escapedPath: String,
        methodExpr: String,
        statusCode: Int
    ) -> String {
        """
                \(accessKeyword) static func \(funcName)<Body: Encodable>(
                    body: Body,
                    path: String = "\(escapedPath)",
                    name: String? = nil,
                    rowId: MockOverrideRowID? = nil,
                    exampleId: String? = nil,
                    isEnabled: Bool = true,
                    contentType: String = "application/json",
                    delayMs: Int? = nil,
                    failureMode: MockFailureMode? = nil,
                    encoder: JSONEncoder = MockOverride.defaultJSONEncoder()
                ) throws -> MockOverride {
                    try MockOverride.json(
                        name: name,
                        rowId: rowId,
                        path: path,
                        method: \(methodExpr),
                        statusCode: \(statusCode),
                        body: body,
                        encoder: encoder,
                        exampleId: exampleId,
                        isEnabled: isEnabled,
                        contentType: contentType,
                        delayMs: delayMs,
                        failureMode: failureMode
                    )
                }
        """
    }

    private static func emptyBodyMethod(
        accessKeyword: String,
        funcName: String,
        escapedPath: String,
        methodExpr: String,
        statusCode: Int
    ) -> String {
        """
                \(accessKeyword) static func \(funcName)(
                    path: String = "\(escapedPath)",
                    name: String? = nil,
                    rowId: MockOverrideRowID? = nil,
                    exampleId: String? = nil,
                    isEnabled: Bool = true,
                    delayMs: Int? = nil,
                    failureMode: MockFailureMode? = nil
                ) -> MockOverride {
                    MockOverride(
                        name: name,
                        rowId: rowId,
                        path: path,
                        method: \(methodExpr),
                        statusCode: \(statusCode),
                        exampleId: exampleId,
                        isEnabled: isEnabled,
                        body: nil,
                        contentType: nil,
                        delayMs: delayMs,
                        failureMode: failureMode
                    )
                }
        """
    }

    private static func rawStringBodyMethod(
        accessKeyword: String,
        funcName: String,
        escapedPath: String,
        methodExpr: String,
        statusCode: Int
    ) -> String {
        """
                \(accessKeyword) static func \(funcName)(
                    body: String? = nil,
                    contentType: String? = nil,
                    path: String = "\(escapedPath)",
                    name: String? = nil,
                    rowId: MockOverrideRowID? = nil,
                    exampleId: String? = nil,
                    isEnabled: Bool = true,
                    delayMs: Int? = nil,
                    failureMode: MockFailureMode? = nil
                ) -> MockOverride {
                    MockOverride(
                        name: name,
                        rowId: rowId,
                        path: path,
                        method: \(methodExpr),
                        statusCode: \(statusCode),
                        exampleId: exampleId,
                        isEnabled: isEnabled,
                        body: body,
                        contentType: contentType,
                        delayMs: delayMs,
                        failureMode: failureMode
                    )
                }
        """
    }

    private static func httpMethodExpression(for methodUpper: String) -> String {
        switch methodUpper {
        case "GET": return ".get"
        case "POST": return ".post"
        case "PUT": return ".put"
        case "DELETE": return ".delete"
        case "PATCH": return ".patch"
        case "HEAD": return ".head"
        case "OPTIONS": return ".options"
        default: return "HTTPRequest.Method(\"\(escapeStringLiteral(methodUpper))\")!"
        }
    }

    private static func escapeStringLiteral(_ s: String) -> String {
        s
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}
