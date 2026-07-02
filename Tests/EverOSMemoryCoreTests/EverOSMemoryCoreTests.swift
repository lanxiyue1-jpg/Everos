import XCTest
@testable import EverOSMemoryCore

final class EverOSMemoryCoreTests: XCTestCase {
    func testAddPayloadUsesInvestmentScopeAndMessageContent() throws {
        let scope = MemoryScope(userID: "wes", appID: "ai-investment-agent", projectID: "value-risk-system")
        let payload = MemoryPayloadBuilder.addPayload(
            scope: scope,
            sessionID: "smoke-001",
            content: "Wes tracks Tencent and downside risk.",
            timestampMilliseconds: 1_789_000_000_000
        )

        XCTAssertEqual(payload["session_id"] as? String, "smoke-001")
        XCTAssertEqual(payload["app_id"] as? String, "ai-investment-agent")
        XCTAssertEqual(payload["project_id"] as? String, "value-risk-system")

        let messages = try XCTUnwrap(payload["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["sender_id"] as? String, "wes")
        XCTAssertEqual(messages[0]["sender_name"] as? String, "Wes")
        XCTAssertEqual(messages[0]["role"] as? String, "user")
        XCTAssertEqual(messages[0]["timestamp"] as? Int64, 1_789_000_000_000)
        XCTAssertEqual(messages[0]["content"] as? String, "Wes tracks Tencent and downside risk.")
    }

    func testSearchPayloadDefaultsToHybridAndTopK() {
        let scope = MemoryScope(userID: "wes", appID: "ai-investment-agent", projectID: "value-risk-system")
        let payload = MemoryPayloadBuilder.searchPayload(
            scope: scope,
            query: "What should Codex know?",
            method: .hybrid,
            topK: 8
        )

        XCTAssertEqual(payload["user_id"] as? String, "wes")
        XCTAssertEqual(payload["app_id"] as? String, "ai-investment-agent")
        XCTAssertEqual(payload["project_id"] as? String, "value-risk-system")
        XCTAssertEqual(payload["query"] as? String, "What should Codex know?")
        XCTAssertEqual(payload["method"] as? String, "hybrid")
        XCTAssertEqual(payload["top_k"] as? Int, 8)
    }

    func testCodexProjectScannerFindsProjectFoldersAndSkipsHiddenDirectories() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("EverOSMemoryStudioTests-\(UUID().uuidString)")
        let visibleProject = root.appendingPathComponent("visible-project")
        let nestedProject = root.appendingPathComponent("nested/agent-project")
        let hiddenProject = root.appendingPathComponent(".hidden-project")
        try FileManager.default.createDirectory(at: visibleProject.appendingPathComponent(".codex"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: nestedProject.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: hiddenProject.appendingPathComponent(".codex"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let projects = CodexProjectScanner.scan(roots: [root], maxDepth: 3)
        let names = projects.map(\.name)

        XCTAssertTrue(names.contains("visible-project"))
        XCTAssertTrue(names.contains("agent-project"))
        XCTAssertFalse(names.contains(".hidden-project"))
        XCTAssertEqual(projects.map(\.path), projects.map(\.path).sorted())
    }

    func testCodexPullCommandBuildsSafeArguments() {
        let scope = MemoryScope(userID: "wes", appID: "ai-investment-agent", projectID: "value-risk-system")
        let command = CodexPullCommand(
            pythonPath: "/tmp/python",
            scriptPath: "/tmp/codex_pull_everos_memory.py",
            serverURL: "http://127.0.0.1:8000"
        )

        let arguments = command.arguments(
            projectRoot: "/tmp/project",
            scope: scope,
            query: "Pull project memory",
            method: .hybrid,
            topK: 12
        )

        XCTAssertEqual(arguments[0], "/tmp/codex_pull_everos_memory.py")
        XCTAssertTrue(arguments.contains("--project-root"))
        XCTAssertTrue(arguments.contains("/tmp/project"))
        XCTAssertTrue(arguments.contains("--method"))
        XCTAssertTrue(arguments.contains("hybrid"))
        XCTAssertTrue(arguments.contains("--top-k"))
        XCTAssertTrue(arguments.contains("12"))
    }
}
