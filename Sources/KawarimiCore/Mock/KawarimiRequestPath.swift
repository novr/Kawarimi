import Foundation

public enum KawarimiRequestPath {
    /// Request path without query or fragment (leading `/` preserved).
    public static func pathOnly(_ rawPath: String?) -> String {
        guard let rawPath, !rawPath.isEmpty else { return "/" }
        var path = rawPath
        if let queryStart = path.firstIndex(of: "?") {
            path = String(path[..<queryStart])
        } else if let fragmentStart = path.firstIndex(of: "#") {
            path = String(path[..<fragmentStart])
        }
        if !path.hasPrefix("/") {
            path = "/" + path
        }
        return path
    }

    /// Joins `baseURL.path` with a client-relative request path so persisted server paths match.
    package static func serverRequestPath(baseURL: URL, requestPath: String?) -> String {
        let relative = pathOnly(requestPath)
        let basePath = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
        let trimmedBase = basePath.hasSuffix("/") ? String(basePath.dropLast()) : basePath
        if trimmedBase.isEmpty { return relative }
        return relative == "/" ? trimmedBase : trimmedBase + relative
    }
}
