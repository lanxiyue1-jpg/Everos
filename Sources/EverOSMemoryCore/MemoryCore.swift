import Foundation

public struct MemoryScope: Equatable, Sendable {
    public var userID: String
    public var appID: String
    public var projectID: String

    public init(userID: String, appID: String, projectID: String) {
        self.userID = userID
        self.appID = appID
        self.projectID = projectID
    }

    public static let investmentDefault = MemoryScope(
        userID: "wes",
        appID: "ai-investment-agent",
        projectID: "value-risk-system"
    )
}

public enum SearchMethod: String, CaseIterable, Identifiable, Sendable {
    case hybrid
    case keyword

    public var id: String { rawValue }
}

public enum MemoryPayloadBuilder {
    public static func addPayload(
        scope: MemoryScope,
        sessionID: String,
        content: String,
        timestampMilliseconds: Int64
    ) -> [String: Any] {
        [
            "session_id": sessionID,
            "app_id": scope.appID,
            "project_id": scope.projectID,
            "messages": [
                [
                    "sender_id": scope.userID,
                    "sender_name": displayName(for: scope.userID),
                    "role": "user",
                    "timestamp": timestampMilliseconds,
                    "content": content
                ]
            ]
        ]
    }

    public static func flushPayload(scope: MemoryScope, sessionID: String) -> [String: Any] {
        [
            "session_id": sessionID,
            "app_id": scope.appID,
            "project_id": scope.projectID
        ]
    }

    public static func searchPayload(
        scope: MemoryScope,
        query: String,
        method: SearchMethod,
        topK: Int
    ) -> [String: Any] {
        [
            "user_id": scope.userID,
            "app_id": scope.appID,
            "project_id": scope.projectID,
            "query": query,
            "method": method.rawValue,
            "top_k": topK
        ]
    }

    private static func displayName(for userID: String) -> String {
        if userID.lowercased() == "wes" {
            return "Wes"
        }
        return userID
    }
}

public struct CodexProject: Identifiable, Equatable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String

    public init(name: String, path: String) {
        self.name = name
        self.path = path
    }
}

public enum CodexProjectScanner {
    public static func scan(roots: [URL], maxDepth: Int) -> [CodexProject] {
        let fileManager = FileManager.default
        var discovered: [CodexProject] = []
        var seen = Set<String>()

        for root in roots {
            scanDirectory(root, remainingDepth: maxDepth, fileManager: fileManager, seen: &seen, discovered: &discovered)
        }

        return discovered.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private static func scanDirectory(
        _ url: URL,
        remainingDepth: Int,
        fileManager: FileManager,
        seen: inout Set<String>,
        discovered: inout [CodexProject]
    ) {
        guard remainingDepth >= 0 else { return }
        let name = url.lastPathComponent
        if name.hasPrefix(".") { return }

        let codexDir = url.appendingPathComponent(".codex").path
        let gitDir = url.appendingPathComponent(".git").path
        if fileManager.fileExists(atPath: codexDir) || fileManager.fileExists(atPath: gitDir) {
            let path = url.path
            if !seen.contains(path) {
                seen.insert(path)
                discovered.append(CodexProject(name: name, path: path))
            }
            return
        }

        guard remainingDepth > 0 else { return }
        let children = (try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsPackageDescendants, .skipsHiddenFiles]
        )) ?? []

        for child in children {
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey])
            if values?.isDirectory == true {
                scanDirectory(child, remainingDepth: remainingDepth - 1, fileManager: fileManager, seen: &seen, discovered: &discovered)
            }
        }
    }
}

public struct CodexPullCommand: Sendable {
    public let pythonPath: String
    public let scriptPath: String
    public let serverURL: String

    public init(pythonPath: String, scriptPath: String, serverURL: String) {
        self.pythonPath = pythonPath
        self.scriptPath = scriptPath
        self.serverURL = serverURL
    }

    public func arguments(
        projectRoot: String,
        scope: MemoryScope,
        query: String,
        method: SearchMethod,
        topK: Int
    ) -> [String] {
        [
            scriptPath,
            "--server-url", serverURL,
            "--project-root", projectRoot,
            "--user-id", scope.userID,
            "--app-id", scope.appID,
            "--project-id", scope.projectID,
            "--query", query,
            "--method", method.rawValue,
            "--top-k", String(topK)
        ]
    }
}
