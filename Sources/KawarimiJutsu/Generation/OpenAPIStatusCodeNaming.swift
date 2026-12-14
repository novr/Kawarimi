import Foundation

enum OpenAPIStatusCodeNaming {
    /// Maps standard HTTP status codes to swift-openapi-generator `Operations.*.Output` case names.
    static func swiftOutputCaseName(for statusCode: Int) -> String? {
        switch statusCode {
        case 200: return "Ok"
        case 201: return "Created"
        case 202: return "Accepted"
        case 203: return "NonAuthoritativeInformation"
        case 204: return "NoContent"
        case 205: return "ResetContent"
        case 206: return "PartialContent"
        case 400: return "BadRequest"
        case 401: return "Unauthorized"
        case 402: return "PaymentRequired"
        case 403: return "Forbidden"
        case 404: return "NotFound"
        case 405: return "MethodNotAllowed"
        case 406: return "NotAcceptable"
        case 408: return "RequestTimeout"
        case 409: return "Conflict"
        case 410: return "Gone"
        case 412: return "PreconditionFailed"
        case 413: return "ContentTooLarge"
        case 415: return "UnsupportedMediaType"
        case 422: return "UnprocessableContent"
        case 429: return "TooManyRequests"
        case 500: return "InternalServerError"
        case 501: return "NotImplemented"
        case 502: return "BadGateway"
        case 503: return "ServiceUnavailable"
        case 504: return "GatewayTimeout"
        default: return nil
        }
    }

    static func methodSuffix(for statusCode: Int) -> String {
        swiftOutputCaseName(for: statusCode) ?? "Status\(statusCode)"
    }
}
