import AppKit
import EverOSMemoryCore
import Foundation
import UniformTypeIdentifiers
import UserNotifications

@MainActor
final class StudioState: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        // Declaration order == sidebar order == ⌘1…⌘7 shortcut order.
        case brain
        case dashboard
        case push
        case pull
        case projects
        case files
        case settings

        var id: String { rawValue }

        var title: String {
            switch self {
            case .brain: return "神经网络"
            case .dashboard: return "总览"
            case .push: return "推送"
            case .pull: return "调取"
            case .projects: return "Codex 项目"
            case .files: return "编辑记忆"
            case .settings: return "设置"
            }
        }

        var symbol: String {
            switch self {
            case .brain: return "brain"
            case .dashboard: return "gauge.with.dots.needle.bottom.50percent"
            case .push: return "square.and.arrow.up"
            case .pull: return "square.and.arrow.down"
            case .projects: return "folder.badge.gearshape"
            case .files: return "doc.text"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    enum HealthState: Equatable {
        case unknown
        case checking
        case ok
        case failed(String)

        var label: String {
            switch self {
            case .unknown: return "未检查"
            case .checking: return "检查中"
            case .ok: return "在线"
            case .failed: return "离线"
            }
        }

        var isOK: Bool {
            if case .ok = self { return true }
            return false
        }
    }

    struct SearchResult: Identifiable, Equatable {
        let id = UUID()
        let subject: String
        let body: String
        let sessionID: String
        let timestamp: String
        let score: Double?
    }

    struct MemoryFile: Identifiable, Equatable {
        var id: String { path }
        let name: String
        let path: String
        let relativePath: String
    }

    struct Template: Identifiable {
        let id = UUID()
        let title: String
        let query: String
        let symbol: String
    }

    struct BackgroundJob: Identifiable, Equatable {
        enum Status: Equatable {
            case running
            case success(String)
            case failure(String)
        }

        let id = UUID()
        let title: String
        let startedAt: Date
        var status: Status

        var isRunning: Bool {
            if case .running = status { return true }
            return false
        }
    }

    @Published var selectedTab: Tab? = .dashboard
    @Published var health: HealthState = .unknown
    @Published var isBusy = false
    @Published var activity: [String] = []
    @Published var backgroundJobs: [BackgroundJob] = []
    @Published var selectedBrainKeywordID: MemoryKeyword.ID? = "EverOS"
    @Published var brainConfiguration = MemoryBrainConfiguration.defaultInvestmentAgent
    @Published var brainSceneRevision = 0

    var runningJobCount: Int { backgroundJobs.filter(\.isRunning).count }

    @discardableResult
    func beginBackgroundJob(_ title: String) -> UUID {
        let job = BackgroundJob(title: title, startedAt: Date(), status: .running)
        backgroundJobs.insert(job, at: 0)
        if backgroundJobs.count > 20 {
            backgroundJobs.removeLast(backgroundJobs.count - 20)
        }
        return job.id
    }

    func completeBackgroundJob(_ id: UUID, success: Bool, message: String) {
        guard let index = backgroundJobs.firstIndex(where: { $0.id == id }) else { return }
        backgroundJobs[index].status = success ? .success(message) : .failure(message)
        let title = backgroundJobs[index].title
        log("\(success ? "后台任务完成" : "后台任务失败"): \(title) — \(message)")
        notifyJobFinished(title: title, success: success, message: message)
    }

    /// Lets you tab away from the app while a multi-minute flush runs and
    /// still find out when it's done, instead of having to keep checking
    /// the background-jobs strip.
    func requestNotificationAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notifyJobFinished(title: String, success: Bool, message: String) {
        let content = UNMutableNotificationContent()
        content.title = success ? "EverOS 后台任务完成" : "EverOS 后台任务失败"
        content.body = message.isEmpty ? title : "\(title) — \(message)"
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    @Published var serverURL = "http://127.0.0.1:8000"
    @Published var everosRoot = "/Users/alexlan/ai-lab/everos-test"
    @Published var memoryRoot = "/Users/alexlan/ai-lab/everos-test/memory-root"
    @Published var userID = "wes"
    @Published var appID = "ai-investment-agent"
    @Published var projectID = "value-risk-system"

    @Published var pushText = ""
    @Published var pushSessionID = ""

    @Published var searchQuery = "What long-term memory should Codex know about Wes's investment research preferences?"
    @Published var searchMethod: SearchMethod = .hybrid
    @Published var topK = 8
    @Published var searchResults: [SearchResult] = []
    @Published var selectedResultID: SearchResult.ID?

    @Published var projects: [CodexProject] = []
    @Published var selectedProjectID: CodexProject.ID?
    @Published var projectSearchRoot = "/Users/alexlan/Documents/Codex"
    @Published var codexPreview = ""

    @Published var memoryFiles: [MemoryFile] = []
    @Published var selectedMemoryFileID: MemoryFile.ID?
    @Published var memoryFileFilter = ""
    @Published var memoryFileContent = ""
    @Published var memoryFileDirty = false

    let templates: [Template] = [
        Template(title: "投资偏好", query: "What investment style and stocks does Wes focus on?", symbol: "chart.line.uptrend.xyaxis"),
        Template(title: "风险偏好", query: "What downside risks, position sizing rules, and valuation constraints should the investment agent remember?", symbol: "shield.lefthalf.filled"),
        Template(title: "Codex 上下文", query: "What long-term memory should Codex know about Wes's investment research preferences?", symbol: "terminal"),
        Template(title: "股票池", query: "Which Hong Kong equities and sectors does Wes often track?", symbol: "building.columns")
    ]

    var scope: MemoryScope {
        MemoryScope(userID: userID, appID: appID, projectID: projectID)
    }

    var selectedProject: CodexProject? {
        projects.first { $0.id == selectedProjectID }
    }

    var selectedMemoryFile: MemoryFile? {
        memoryFiles.first { $0.id == selectedMemoryFileID }
    }

    var selectedBrainKeyword: MemoryKeyword? {
        let selectedID = selectedBrainKeywordID ?? brainGraph.nodes.first?.id
        return brainConfiguration.keywords.first { $0.id == selectedID }
            ?? brainGraph.nodes.first?.keyword
    }

    var brainGraph: MemoryBrainGraph {
        MemoryBrainLayout.generate(keywords: brainConfiguration.keywords)
    }

    var brainConfigurationPath: String {
        "\(everosRoot)/memory-brain.json"
    }

    var filteredMemoryFiles: [MemoryFile] {
        guard !memoryFileFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return memoryFiles
        }
        return memoryFiles.filter {
            $0.relativePath.localizedCaseInsensitiveContains(memoryFileFilter)
                || $0.name.localizedCaseInsensitiveContains(memoryFileFilter)
        }
    }

    func bootstrap() async {
        log("App ready. EverOS root: \(everosRoot)")
        loadBrainConfiguration()
        requestNotificationAuthorization()
        await checkHealth()
        loadMemoryFiles()
    }

    func checkHealth() async {
        health = .checking
        do {
            let object = try await requestJSON(url: "\(serverURL)/health", method: "GET", payload: nil, timeout: 8)
            if object["status"] as? String == "ok" {
                health = .ok
                log("Health OK: \(serverURL)")
            } else {
                health = .failed("Unexpected response")
                log("Health returned unexpected response.")
            }
        } catch {
            health = .failed(error.localizedDescription)
            log("Health failed: \(error.localizedDescription)")
        }
    }

    func restartService() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let output = try await runProcess(
                executable: "/bin/zsh",
                arguments: ["-lc", "launchctl kickstart -k gui/$(id -u)/local.everos.ollama"],
                currentDirectory: everosRoot
            )
            log(output.isEmpty ? "Restart requested for local.everos.ollama." : output)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await checkHealth()
        } catch {
            log("Restart failed: \(error.localizedDescription)")
        }
    }

    /// Adds the memory synchronously (fast). When `flush` is set, extraction
    /// is kicked off as a background job instead of being awaited here, so
    /// the UI is never pinned to a multi-minute local-LLM call — the caller
    /// can keep using the app and check progress via `backgroundJobs`.
    func saveMemory(flush: Bool) async {
        let content = pushText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else {
            log("Push skipped: memory text is empty.")
            return
        }
        isBusy = true

        let session = pushSessionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "studio-push-\(Self.compactTimestamp())"
            : pushSessionID.trimmingCharacters(in: .whitespacesAndNewlines)
        pushSessionID = session

        do {
            let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
            let addPayload = MemoryPayloadBuilder.addPayload(
                scope: scope,
                sessionID: session,
                content: content,
                timestampMilliseconds: timestamp
            )
            let add = try await requestJSON(
                url: "\(serverURL)/api/v1/memory/add",
                method: "POST",
                payload: addPayload,
                timeout: 120
            )
            log("Push add: \(summarize(add))")
        } catch {
            log("Push failed: \(error.localizedDescription)")
            isBusy = false
            return
        }
        isBusy = false

        guard flush else { return }

        let jobID = beginBackgroundJob("抽取记忆 · \(session)")
        let flushScope = scope
        let flushURL = "\(serverURL)/api/v1/memory/flush"
        Task {
            do {
                let flushPayload = MemoryPayloadBuilder.flushPayload(scope: flushScope, sessionID: session)
                let flushed = try await requestJSON(url: flushURL, method: "POST", payload: flushPayload, timeout: 900)
                completeBackgroundJob(jobID, success: true, message: summarize(flushed))
            } catch {
                completeBackgroundJob(jobID, success: false, message: error.localizedDescription)
            }
        }
    }

    func importMemoryFile(mode: String) async {
        let panel = NSOpenPanel()
        panel.title = "选择要导入的记忆文件"
        panel.allowedContentTypes = [
            UTType.plainText,
            UTType.text,
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText
        ]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let fileURL = panel.url else { return }

        isBusy = true
        defer { isBusy = false }
        do {
            let output = try await runProcess(
                executable: "\(everosRoot)/.venv/bin/python",
                arguments: [
                    "\(everosRoot)/tools/everos_import_memory_file.py",
                    "--mode", mode,
                    "--server-url", serverURL,
                    "--user-id", userID,
                    "--app-id", appID,
                    "--project-id", projectID,
                    fileURL.path
                ],
                currentDirectory: everosRoot
            )
            log(output)
            loadMemoryFiles()
        } catch {
            log("Import failed: \(error.localizedDescription)")
        }
    }

    func searchMemory(copyAfterSearch: Bool = false) async {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            log("Search skipped: query is empty.")
            return
        }
        isBusy = true
        defer { isBusy = false }

        do {
            let payload = MemoryPayloadBuilder.searchPayload(scope: scope, query: query, method: searchMethod, topK: topK)
            let object = try await requestJSON(
                url: "\(serverURL)/api/v1/memory/search",
                method: "POST",
                payload: payload,
                timeout: 180
            )
            searchResults = parseSearchResults(object)
            selectedResultID = searchResults.first?.id
            let message = "Search returned \(searchResults.count) result(s)."
            log(message)
            if copyAfterSearch {
                copySearchResults()
            }
        } catch {
            log("Search failed: \(error.localizedDescription)")
        }
    }

    func applyTemplate(_ template: Template) {
        searchQuery = template.query
        selectedTab = .pull
    }

    func applyBrainKeyword(_ keyword: MemoryKeyword) {
        selectedBrainKeywordID = keyword.id
        searchQuery = keyword.query
        selectedTab = .pull
        log("Brain keyword selected: \(keyword.title)")
    }

    func searchBrainKeyword(_ keyword: MemoryKeyword) async {
        applyBrainKeyword(keyword)
        await searchMemory()
    }

    func loadBrainConfiguration() {
        let url = URL(fileURLWithPath: brainConfigurationPath)
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                let data = try Data(contentsOf: url)
                brainConfiguration = try JSONDecoder().decode(MemoryBrainConfiguration.self, from: data).normalized()
                log("Loaded memory brain config: \(url.path)")
            } else {
                brainConfiguration = .defaultInvestmentAgent.normalized()
                saveBrainConfiguration(logSuccess: false)
                log("Created default memory brain config: \(url.path)")
            }
            ensureSelectedBrainKeyword()
            brainSceneRevision += 1
        } catch {
            brainConfiguration = .defaultInvestmentAgent.normalized()
            ensureSelectedBrainKeyword()
            brainSceneRevision += 1
            log("Load brain config failed, using defaults: \(error.localizedDescription)")
        }
    }

    func saveBrainConfiguration(logSuccess: Bool = true) {
        do {
            brainConfiguration = brainConfiguration.normalized()
            ensureSelectedBrainKeyword()
            let url = URL(fileURLWithPath: brainConfigurationPath)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(brainConfiguration)
            try data.write(to: url, options: [.atomic])
            brainSceneRevision += 1
            if logSuccess {
                log("Saved memory brain config: \(url.path)")
            }
        } catch {
            log("Save brain config failed: \(error.localizedDescription)")
        }
    }

    func upsertBrainKeyword(_ keyword: MemoryKeyword) {
        var keywords = brainConfiguration.keywords
        if let index = keywords.firstIndex(where: { $0.id == keyword.id }) {
            keywords[index] = keyword
        } else {
            keywords.append(keyword)
        }
        brainConfiguration = MemoryBrainConfiguration(version: brainConfiguration.version, keywords: keywords).normalized()
        selectedBrainKeywordID = brainConfiguration.keywords.first { $0.title == keyword.title }?.id ?? keyword.id
        saveBrainConfiguration()
        log("Updated brain keyword: \(keyword.title)")
    }

    func toggleSelectedBrainKeywordVisibility() {
        guard let selectedBrainKeywordID,
              let index = brainConfiguration.keywords.firstIndex(where: { $0.id == selectedBrainKeywordID }) else { return }
        brainConfiguration.keywords[index].isEnabled.toggle()
        saveBrainConfiguration()
        log("\(brainConfiguration.keywords[index].isEnabled ? "Enabled" : "Hidden") brain keyword: \(brainConfiguration.keywords[index].title)")
    }

    func resetBrainConfigurationToDefaults() {
        brainConfiguration = .defaultInvestmentAgent.normalized()
        selectedBrainKeywordID = "EverOS"
        saveBrainConfiguration()
        log("Reset memory brain config to defaults.")
    }

    func suggestBrainKeywordsFromMemory() async {
        if searchResults.isEmpty {
            await searchMemory()
        }
        let memoryText = searchResults.map { "\($0.subject)\n\($0.body)" }.joined(separator: "\n\n")
        guard !memoryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            log("Brain keyword generation skipped: no memory search text available.")
            return
        }
        let existingTitles = Set(brainConfiguration.keywords.map(\.title))
        let suggestions = MemoryBrainKeywordSuggester.suggest(from: memoryText, existingTitles: existingTitles, limit: 8)
        guard !suggestions.isEmpty else {
            log("No new brain keywords found in current memory results.")
            return
        }
        brainConfiguration.keywords.append(contentsOf: suggestions)
        brainConfiguration = brainConfiguration.normalized()
        selectedBrainKeywordID = suggestions.first?.id
        saveBrainConfiguration()
        log("Generated \(suggestions.count) brain keyword(s) from memory results.")
    }

    func openBrainConfigurationFile() {
        saveBrainConfiguration(logSuccess: false)
        openPath(brainConfigurationPath)
    }

    func copySearchResults() {
        let text = renderSearchResults()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        log("Copied \(searchResults.count) memory result(s) to clipboard.")
    }

    func scanProjects() {
        let roots = [
            URL(fileURLWithPath: projectSearchRoot),
            URL(fileURLWithPath: "/Users/alexlan/Documents"),
            URL(fileURLWithPath: "/Users/alexlan/ai-lab")
        ]
        projects = CodexProjectScanner.scan(roots: roots, maxDepth: 4)
        if selectedProjectID == nil {
            selectedProjectID = projects.first?.id
        }
        log("Scanned Codex projects: \(projects.count)")
    }

    func previewForSelectedProject() async {
        await searchMemory()
        codexPreview = renderSearchResults()
    }

    func pullMemoryToSelectedProject() async {
        guard let project = selectedProject else {
            log("Pull skipped: no Codex project selected.")
            return
        }
        isBusy = true
        defer { isBusy = false }
        let command = CodexPullCommand(
            pythonPath: "\(everosRoot)/.venv/bin/python",
            scriptPath: "\(everosRoot)/tools/codex_pull_everos_memory.py",
            serverURL: serverURL
        )
        do {
            let output = try await runProcess(
                executable: command.pythonPath,
                arguments: command.arguments(
                    projectRoot: project.path,
                    scope: scope,
                    query: searchQuery,
                    method: searchMethod,
                    topK: topK
                ),
                currentDirectory: project.path
            )
            log(output)
        } catch {
            log("Pull to Codex failed: \(error.localizedDescription)")
        }
    }

    func loadMemoryFiles() {
        let root = URL(fileURLWithPath: memoryRoot)
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsPackageDescendants]
        )
        var files: [MemoryFile] = []
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "md" else { continue }
            let relative = url.path.replacingOccurrences(of: memoryRoot + "/", with: "")
            files.append(MemoryFile(name: url.lastPathComponent, path: url.path, relativePath: relative))
        }
        memoryFiles = files.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        if selectedMemoryFileID == nil {
            selectedMemoryFileID = memoryFiles.first?.id
            loadSelectedMemoryFile()
        }
    }

    func loadSelectedMemoryFile() {
        guard let file = selectedMemoryFile else {
            memoryFileContent = ""
            return
        }
        do {
            memoryFileContent = try String(contentsOfFile: file.path, encoding: .utf8)
            memoryFileDirty = false
            log("Opened memory file: \(file.relativePath)")
        } catch {
            log("Open file failed: \(error.localizedDescription)")
        }
    }

    func saveSelectedMemoryFile(sync: Bool) async {
        guard let file = selectedMemoryFile else { return }
        do {
            try memoryFileContent.write(toFile: file.path, atomically: true, encoding: .utf8)
            memoryFileDirty = false
            log("Saved memory file: \(file.relativePath)")
            if sync {
                let output = try await runProcess(
                    executable: "\(everosRoot)/.venv/bin/everos",
                    arguments: ["cascade", "--root", memoryRoot, "sync", file.path],
                    currentDirectory: everosRoot
                )
                log(output.isEmpty ? "Sync complete: \(file.relativePath)" : output)
            }
        } catch {
            log("Save/sync failed: \(error.localizedDescription)")
        }
    }

    func openPath(_ path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func openSelectedProjectMemory() {
        guard let project = selectedProject else { return }
        openPath("\(project.path)/.codex/everos-memory.md")
    }

    func openSelectedProjectAgentsFile() {
        guard let project = selectedProject else { return }
        openPath("\(project.path)/AGENTS.md")
    }

    private func parseSearchResults(_ object: [String: Any]) -> [SearchResult] {
        let data = object["data"] as? [String: Any]
        let episodes = data?["episodes"] as? [[String: Any]] ?? []
        return episodes.map { item in
            let subject = item["subject"] as? String
                ?? item["title"] as? String
                ?? "Untitled memory"
            let body = item["episode"] as? String
                ?? item["content"] as? String
                ?? item["summary"] as? String
                ?? ""
            return SearchResult(
                subject: subject,
                body: body,
                sessionID: item["session_id"] as? String ?? "",
                timestamp: item["timestamp"] as? String ?? "",
                score: item["score"] as? Double
            )
        }
    }

    private func renderSearchResults() -> String {
        var lines = [
            "# EverOS Memory Context",
            "",
            "- User: \(userID)",
            "- App: \(appID)",
            "- Project: \(projectID)",
            "- Query: \(searchQuery)",
            ""
        ]
        if searchResults.isEmpty {
            lines.append("No matching memory was returned.")
            return lines.joined(separator: "\n")
        }
        for (index, result) in searchResults.enumerated() {
            lines.append("## \(index + 1). \(result.subject)")
            if !result.sessionID.isEmpty { lines.append("- Session: \(result.sessionID)") }
            if !result.timestamp.isEmpty { lines.append("- Timestamp: \(result.timestamp)") }
            if let score = result.score { lines.append(String(format: "- Score: %.4f", score)) }
            lines.append("")
            lines.append(result.body)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private func requestJSON(
        url: String,
        method: String,
        payload: [String: Any]?,
        timeout: TimeInterval
    ) async throws -> [String: Any] {
        guard let endpoint = URL(string: url) else {
            throw StudioError.message("Invalid URL: \(url)")
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = method
        request.timeoutInterval = timeout
        if let payload {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        }
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        let (data, response) = try await URLSession(configuration: config).data(for: request)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw StudioError.message("HTTP request failed: \(body)")
        }
        let json = try JSONSerialization.jsonObject(with: data)
        guard let object = json as? [String: Any] else {
            throw StudioError.message("Response was not a JSON object.")
        }
        return object
    }

    private func runProcess(executable: String, arguments: [String], currentDirectory: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.currentDirectoryURL = URL(fileURLWithPath: currentDirectory)
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            if process.terminationStatus != 0 {
                throw StudioError.message(output.isEmpty ? "Process failed with exit \(process.terminationStatus)" : output)
            }
            return output.trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
    }

    private func summarize(_ object: [String: Any]) -> String {
        if let data = object["data"] as? [String: Any],
           let status = data["status"] as? String {
            return status
        }
        if let requestID = object["request_id"] as? String {
            return "request_id=\(requestID)"
        }
        return "ok"
    }

    private func log(_ message: String) {
        let stamp = DateFormatter.activity.string(from: Date())
        activity.insert("[\(stamp)] \(message)", at: 0)
        if activity.count > 120 {
            activity.removeLast(activity.count - 120)
        }
    }

    private func ensureSelectedBrainKeyword() {
        if let selectedBrainKeywordID,
           brainConfiguration.keywords.contains(where: { $0.id == selectedBrainKeywordID }) {
            return
        }
        selectedBrainKeywordID = brainConfiguration.keywords.first(where: \.isEnabled)?.id
            ?? brainConfiguration.keywords.first?.id
    }

    private static func compactTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}

enum StudioError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

private extension DateFormatter {
    static let activity: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}
