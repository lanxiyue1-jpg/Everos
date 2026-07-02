import EverOSMemoryCore
import SwiftUI

struct StudioRootView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            VStack(spacing: 0) {
                HeaderBar()
                Divider()
                BackgroundJobsStrip()
                Group {
                    switch state.selectedTab ?? .dashboard {
                    case .brain: BrainView()
                    case .dashboard: DashboardView()
                    case .push: PushView()
                    case .pull: PullView()
                    case .projects: ProjectsView()
                    case .files: FilesView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                ActivityLogView()
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }
}

/// Explicit tappable rows instead of `List(selection:)`. The stock sidebar
/// List relies on NSTableView row hit-testing, which turned out unreliable
/// in this hand-assembled app bundle (clicks registered no selection
/// change) — plain Buttons driving `state.selectedTab` directly are more
/// predictable and give full control over the hit area.
private struct SidebarView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 30, height: 30)
                        .overlay(Image(systemName: "brain.head.profile").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Memory Studio")
                            .font(.system(.subheadline, weight: .semibold))
                        Text("EverOS")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 2) {
                    ForEach(StudioState.Tab.allCases) { tab in
                        SidebarRow(tab: tab, isSelected: state.selectedTab == tab) {
                            withAnimation(.snappy(duration: 0.2)) {
                                state.selectedTab = tab
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
        }
        .background(.ultraThinMaterial)
    }
}

private struct SidebarRow: View {
    let tab: StudioState.Tab
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .frame(width: 18)
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : (isHovering ? Color.primary.opacity(0.06) : Color.clear))
            )
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
    }
}

private struct HeaderBar: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        HStack(spacing: 12) {
            StatusPill()
            VStack(alignment: .leading, spacing: 1) {
                Text(state.selectedTab?.title ?? "总览")
                    .font(.system(.title3, weight: .semibold))
                Text("\(state.userID) / \(state.appID) / \(state.projectID)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if state.runningJobCount > 0 {
                Label("\(state.runningJobCount) 个后台任务", systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            if state.isBusy {
                ProgressView()
                    .controlSize(.small)
            }
            Button {
                Task { await state.checkHealth() }
            } label: {
                Label("检查", systemImage: "arrow.clockwise")
            }
            Button {
                Task { await state.restartService() }
            } label: {
                Label("重启服务", systemImage: "bolt.circle")
            }
        }
        .animation(.easeOut(duration: 0.2), value: state.runningJobCount)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.bar)
    }
}

private struct StatusPill: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.health.isOK ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .shadow(color: (state.health.isOK ? Color.green : Color.orange).opacity(0.6), radius: 3)
            Text(state.health.label)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(.regularMaterial))
        .overlay(Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.75))
        .animation(.easeOut(duration: 0.2), value: state.health)
    }
}

/// Non-blocking status strip for slow background work (e.g. LLM extraction).
/// Only visible while there is at least one job to show, so it stays out of
/// the way during the common fast-path (quick save, search).
private struct BackgroundJobsStrip: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        if !state.backgroundJobs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(state.backgroundJobs) { job in
                        JobChip(job: job)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .animation(.snappy(duration: 0.25), value: state.backgroundJobs)
            Divider()
        }
    }
}

private struct JobChip: View {
    let job: StudioState.BackgroundJob

    private var tint: Color {
        switch job.status {
        case .running: return .blue
        case .success: return .green
        case .failure: return .red
        }
    }

    private var statusText: String {
        switch job.status {
        case .running: return "运行中"
        case .success(let message): return message.isEmpty ? "完成" : message
        case .failure(let message): return "失败：\(message)"
        }
    }

    private var statusSymbol: String {
        switch job.status {
        case .running: return "clock"
        case .success: return "checkmark.circle.fill"
        case .failure: return "xmark.circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            if job.isRunning {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: statusSymbol)
                    .font(.caption)
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(job.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(statusText)
                        .lineLimit(1)
                    if job.isRunning {
                        TimelineView(.periodic(from: job.startedAt, by: 1)) { context in
                            Text(elapsed(from: job.startedAt, to: context.date))
                        }
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: 240, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous).stroke(tint.opacity(0.4)))
    }

    private func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "· %d:%02d", seconds / 60, seconds % 60)
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 14) {
                    QuickAction(
                        title: "推送新记忆",
                        subtitle: "粘贴内容后保存并抽取",
                        symbol: "square.and.arrow.up.fill",
                        tint: .blue
                    ) {
                        state.selectedTab = .push
                    }
                    QuickAction(
                        title: "调取给 Codex",
                        subtitle: "搜索、复制或写入项目",
                        symbol: "square.and.arrow.down.fill",
                        tint: .indigo
                    ) {
                        state.selectedTab = .pull
                    }
                    QuickAction(
                        title: "项目桥接",
                        subtitle: "把记忆注入 .codex",
                        symbol: "folder.badge.gearshape",
                        tint: .teal
                    ) {
                        state.selectedTab = .projects
                    }
                }

                HStack(spacing: 14) {
                    StatTile(title: "记忆文件", value: "\(state.memoryFiles.count)", symbol: "doc.text.fill", tint: .purple)
                    StatTile(title: "Codex 项目", value: "\(state.projects.count)", symbol: "folder.fill", tint: .teal)
                    StatTile(title: "后台任务", value: "\(state.runningJobCount)", symbol: "clock.arrow.circlepath", tint: .blue)
                }

                SectionPanel(title: "常用调取模板", symbol: "sparkle.magnifyingglass") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                        ForEach(state.templates) { template in
                            Button {
                                state.applyTemplate(template)
                            } label: {
                                HStack {
                                    Image(systemName: template.symbol)
                                        .font(.title3)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(template.title)
                                            .font(.headline)
                                        Text(template.query)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                                .padding(12)
                            }
                            .buttonStyle(.plain)
                            .background(RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous).fill(.quaternary.opacity(0.5)))
                            .hoverLift()
                        }
                    }
                }

                SectionPanel(title: "当前服务", symbol: "server.rack") {
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                        GridRow { Text("Server"); Text(state.serverURL).foregroundStyle(.secondary) }
                        GridRow { Text("EverOS Root"); Text(state.everosRoot).foregroundStyle(.secondary) }
                        GridRow { Text("Memory Root"); Text(state.memoryRoot).foregroundStyle(.secondary) }
                    }
                    .textSelection(.enabled)
                }
            }
            .padding(22)
        }
    }
}

private struct BrainView: View {
    var body: some View {
        MemoryBrainPanel()
            .padding(22)
    }
}

private struct MemoryBrainPanel: View {
    @EnvironmentObject private var state: StudioState
    @State private var editorDraft: BrainKeywordDraft?

    private var selected: MemoryKeyword? {
        state.selectedBrainKeyword
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                Label("记忆神经网络", systemImage: "brain")
                    .font(.headline)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(MemoryKeywordCategory.allCases, id: \.rawValue) { category in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(categoryColor(category))
                                .frame(width: 7, height: 7)
                            Text(categoryTitle(category))
                                .font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(alignment: .top, spacing: 16) {
                ZStack {
                    // Deep-space backdrop: the HDR bloom in the scene only
                    // reads as "glow" against a dark ground.
                    RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.05, green: 0.07, blue: 0.16),
                                    Color(red: 0.02, green: 0.03, blue: 0.09)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    RadialGradient(
                        colors: [Color(red: 0.13, green: 0.24, blue: 0.55).opacity(0.55), Color.clear],
                        center: .init(x: 0.5, y: 0.42),
                        startRadius: 20,
                        endRadius: 300
                    )
                    MemoryBrainSceneView(
                        graph: state.brainGraph,
                        selectedKeywordID: $state.selectedBrainKeywordID
                    ) { keyword in
                        Task { await state.searchBrainKeyword(keyword) }
                    }
                    .id(state.brainSceneRevision)
                    .padding(2)

                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text("拖动旋转 · 滚轮缩放 · 双击调取")
                                .font(.caption2)
                                .foregroundStyle(Color.white.opacity(0.38))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.07)))
                                .padding(10)
                        }
                    }
                    .allowsHitTesting(false)
                }
                .frame(minHeight: 330, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.35), Color.indigo.opacity(0.2), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .help("拖动旋转，滚轮缩放，双击关键词调取。")

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    if let selected {
                        HStack(spacing: 8) {
                            Image(systemName: categorySymbol(selected.category))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(categoryColor(selected.category))
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(categoryColor(selected.category).opacity(0.15)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selected.title)
                                    .font(.title3.weight(.semibold))
                                    .lineLimit(2)
                                Text(categoryTitle(selected.category))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text(selected.query)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                            .textSelection(.enabled)

                        Button {
                            Task { await state.searchBrainKeyword(selected) }
                        } label: {
                            Label("用它调取", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)

                        HStack(spacing: 8) {
                            Button {
                                editorDraft = BrainKeywordDraft(keyword: selected)
                            } label: {
                                Label("编辑", systemImage: "pencil")
                            }
                            Button {
                                state.toggleSelectedBrainKeywordVisibility()
                            } label: {
                                Label(selected.isEnabled ? "隐藏" : "显示", systemImage: selected.isEnabled ? "eye.slash" : "eye")
                            }
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                editorDraft = BrainKeywordDraft.new()
                            } label: {
                                Label("新增节点", systemImage: "plus.circle")
                            }
                            Button {
                                Task { await state.suggestBrainKeywordsFromMemory() }
                            } label: {
                                Label("从记忆生成", systemImage: "sparkles")
                            }
                            Button {
                                state.openBrainConfigurationFile()
                            } label: {
                                Label("打开 JSON", systemImage: "doc.text")
                            }
                            Button(role: .destructive) {
                                state.resetBrainConfigurationToDefaults()
                            } label: {
                                Label("恢复默认", systemImage: "arrow.counterclockwise")
                            }
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        VStack(alignment: .leading, spacing: 6) {
                            Label("\(state.brainGraph.nodes.count) / \(state.brainConfiguration.keywords.count) 个节点", systemImage: "circle.hexagongrid")
                            Label("\(state.brainGraph.edges.count) 条记忆连接", systemImage: "point.3.connected.trianglepath.dotted")
                            Text(state.brainConfigurationPath)
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 250, alignment: .topLeading)
            }
        }
        .panelBackground()
        .sheet(item: $editorDraft) { draft in
            BrainKeywordEditorSheet(initialDraft: draft) { keyword in
                state.upsertBrainKeyword(keyword)
                editorDraft = nil
            } onCancel: {
                editorDraft = nil
            }
        }
    }

    private func categoryTitle(_ category: MemoryKeywordCategory) -> String {
        switch category {
        case .investing: return "投资"
        case .company: return "股票"
        case .risk: return "风控"
        case .agent: return "Agent"
        case .model: return "模型"
        case .memory: return "记忆"
        }
    }

    private func categorySymbol(_ category: MemoryKeywordCategory) -> String {
        switch category {
        case .investing: return "chart.line.uptrend.xyaxis"
        case .company: return "building.columns"
        case .risk: return "shield.lefthalf.filled"
        case .agent: return "terminal"
        case .model: return "cpu"
        case .memory: return "brain.head.profile"
        }
    }

    private func categoryColor(_ category: MemoryKeywordCategory) -> Color {
        switch category {
        case .investing: return .blue
        case .company: return .teal
        case .risk: return .orange
        case .agent: return .indigo
        case .model: return .pink
        case .memory: return .cyan
        }
    }
}

private struct BrainKeywordDraft: Identifiable {
    let editorID = UUID()
    var keywordID: String
    var title: String
    var category: MemoryKeywordCategory
    var query: String
    var weight: Double
    var isEnabled: Bool

    var id: UUID { editorID }

    static func new() -> BrainKeywordDraft {
        BrainKeywordDraft(
            keywordID: "",
            title: "",
            category: .memory,
            query: "",
            weight: 0.75,
            isEnabled: true
        )
    }

    init(keyword: MemoryKeyword) {
        keywordID = keyword.id
        title = keyword.title
        category = keyword.category
        query = keyword.query
        weight = Double(keyword.weight)
        isEnabled = keyword.isEnabled
    }

    private init(
        keywordID: String,
        title: String,
        category: MemoryKeywordCategory,
        query: String,
        weight: Double,
        isEnabled: Bool
    ) {
        self.keywordID = keywordID
        self.title = title
        self.category = category
        self.query = query
        self.weight = weight
        self.isEnabled = isEnabled
    }

    var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var keyword: MemoryKeyword {
        MemoryKeyword(
            id: keywordID,
            title: title,
            category: category,
            query: query,
            weight: Float(weight),
            isEnabled: isEnabled
        )
    }
}

private struct BrainKeywordEditorSheet: View {
    @State private var draft: BrainKeywordDraft
    let onSave: (MemoryKeyword) -> Void
    let onCancel: () -> Void

    init(
        initialDraft: BrainKeywordDraft,
        onSave: @escaping (MemoryKeyword) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: initialDraft)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(draft.keywordID.isEmpty ? "新增神经节点" : "编辑神经节点", systemImage: "brain")
                    .font(.title3.weight(.semibold))
                Spacer()
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("名称")
                    TextField("例如 Tencent / margin of safety", text: $draft.title)
                        .textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("分类")
                    Picker("", selection: $draft.category) {
                        ForEach(MemoryKeywordCategory.allCases, id: \.rawValue) { category in
                            Text(categoryTitle(category)).tag(category)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }
                GridRow {
                    Text("权重")
                    HStack {
                        Slider(value: $draft.weight, in: 0.1...1.0, step: 0.05)
                        Text(String(format: "%.2f", draft.weight))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 42, alignment: .trailing)
                    }
                }
                GridRow {
                    Text("启用")
                    Toggle("", isOn: $draft.isEnabled)
                        .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("调取问题")
                    .font(.subheadline.weight(.semibold))
                TextField("这个节点被点击时，用什么问题搜索 EverOS 记忆？", text: $draft.query, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                Button("保存") {
                    onSave(draft.keyword)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!draft.canSave)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private func categoryTitle(_ category: MemoryKeywordCategory) -> String {
        switch category {
        case .investing: return "投资"
        case .company: return "股票"
        case .risk: return "风控"
        case .agent: return "Agent"
        case .model: return "模型"
        case .memory: return "记忆"
        }
    }
}

private struct PushView: View {
    @EnvironmentObject private var state: StudioState
    @State private var showAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionPanel(title: "一键推送", symbol: "square.and.arrow.up") {
                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: $state.pushText)
                        .font(.system(.body, design: .rounded))
                        .frame(minHeight: 240)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))

                    HStack {
                        Button {
                            Task { await state.saveMemory(flush: false) }
                        } label: {
                            Label("快速保存", systemImage: "tray.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                        Text("秒级完成，先落库；需要深度整理再用下面的抽取。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    DisclosureGroup("高级选项", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("session_id 自动生成", text: $state.pushSessionID)
                                .textFieldStyle(.roundedBorder)
                            HStack {
                                Button {
                                    Task { await state.saveMemory(flush: true) }
                                } label: {
                                    Label("保存并抽取（后台运行）", systemImage: "bolt.fill")
                                }
                                Text("提交后立刻返回，抽取在后台跑，完成状态看上方任务条。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .font(.subheadline)
                }
            }

            SectionPanel(title: "批量导入", symbol: "doc.badge.plus") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button {
                            Task { await state.importMemoryFile(mode: "direct-md") }
                        } label: {
                            Label("Direct Import + Sync Index", systemImage: "bolt.horizontal.circle")
                        }
                        .buttonStyle(.borderedProminent)
                        Text("长文件默认走这个，快且不依赖本地 LLM。")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                    DisclosureGroup("高级选项") {
                        HStack {
                            Button {
                                Task { await state.importMemoryFile(mode: "api") }
                            } label: {
                                Label("LLM Import + Flush", systemImage: "brain.head.profile")
                            }
                            Text("只适合小片段，会逐块调用本地模型，比较慢。")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                        .padding(.top, 6)
                    }
                    .font(.subheadline)
                }
            }
            Spacer()
        }
        .padding(22)
    }
}

private struct PullView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                SectionPanel(title: "一键调取", symbol: "magnifyingglass.circle") {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("输入要调取的记忆问题", text: $state.searchQuery, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                        HStack {
                            Button {
                                Task { await state.searchMemory() }
                            } label: {
                                Label("搜索", systemImage: "magnifyingglass")
                            }
                            .buttonStyle(.borderedProminent)
                            Button {
                                state.copySearchResults()
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                            }
                            Spacer()
                        }
                        DisclosureGroup("高级选项") {
                            HStack {
                                Picker("方法", selection: $state.searchMethod) {
                                    ForEach(SearchMethod.allCases) { method in
                                        Text(method.rawValue).tag(method)
                                    }
                                }
                                .frame(width: 180)
                                Stepper("Top \(state.topK)", value: $state.topK, in: 1...20)
                                Spacer()
                            }
                            .padding(.top, 6)
                        }
                        .font(.subheadline)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(state.searchResults) { result in
                            SelectableRow(isSelected: state.selectedResultID == result.id, action: {
                                state.selectedResultID = result.id
                            }) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(result.subject)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(result.body)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(3)
                                }
                            }
                        }
                    }
                }
            }
            .frame(minWidth: 420)

            ResultDetailView()
                .frame(minWidth: 420)
        }
        .padding(22)
    }
}

private struct ResultDetailView: View {
    @EnvironmentObject private var state: StudioState

    var selected: StudioState.SearchResult? {
        state.searchResults.first { $0.id == state.selectedResultID } ?? state.searchResults.first
    }

    var body: some View {
        SectionPanel(title: "调取结果", symbol: "doc.text.magnifyingglass") {
            if let selected {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(selected.subject)
                            .font(.title3.weight(.semibold))
                        if !selected.sessionID.isEmpty {
                            Text("Session: \(selected.sessionID)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(selected.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(4)
                }
            } else {
                EmptyStateView(
                    title: "还没有搜索结果",
                    subtitle: "运行一次搜索后，这里会显示可复制给 Codex 的记忆。",
                    symbol: "magnifyingglass"
                )
            }
        }
    }
}

private struct ProjectsView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                SectionPanel(title: "Codex 项目扫描", symbol: "folder") {
                    HStack {
                        TextField("扫描根目录", text: $state.projectSearchRoot)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            state.scanProjects()
                        } label: {
                            Label("刷新", systemImage: "arrow.clockwise")
                        }
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(state.projects) { project in
                            SelectableRow(isSelected: state.selectedProjectID == project.id, action: {
                                state.selectedProjectID = project.id
                            }) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(project.name)
                                        .font(.headline)
                                    Text(project.path)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .frame(minWidth: 360)

            SectionPanel(title: "拉取到项目", symbol: "terminal") {
                VStack(alignment: .leading, spacing: 12) {
                    if let project = state.selectedProject {
                        Text(project.path)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        HStack {
                            Button {
                                Task { await state.previewForSelectedProject() }
                            } label: {
                                Label("预览调取内容", systemImage: "eye")
                            }
                            Button {
                                Task { await state.pullMemoryToSelectedProject() }
                            } label: {
                                Label("写入记忆 + 更新 AGENTS.md", systemImage: "arrow.down.doc")
                            }
                            .buttonStyle(.borderedProminent)
                            Button {
                                state.openSelectedProjectMemory()
                            } label: {
                                Label("打开记忆文件", systemImage: "doc")
                            }
                            Button {
                                state.openSelectedProjectAgentsFile()
                            } label: {
                                Label("打开 AGENTS.md", systemImage: "doc.text")
                            }
                        }
                        Text("写入会同时更新 .codex/everos-memory.md（已 gitignore，存放实际内容）和 AGENTS.md 里的 everos:start/end 区块（只放一句指向该文件的指令，不含隐私内容，可以放心提交到仓库）。Codex 打开项目时读 AGENTS.md 就会自动跟着去读记忆文件。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $state.codexPreview)
                            .font(.system(.body, design: .monospaced))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
                    } else {
                        EmptyStateView(
                            title: "选择一个项目",
                            subtitle: "选中项目后可以把 EverOS 记忆写入它的 .codex 文件夹，并自动更新 AGENTS.md。",
                            symbol: "folder.badge.questionmark"
                        )
                    }
                }
            }
            .frame(minWidth: 520)
        }
        .padding(22)
        .onAppear {
            if state.projects.isEmpty {
                state.scanProjects()
            }
        }
    }
}

private struct FilesView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField("过滤 Markdown", text: $state.memoryFileFilter)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        state.loadMemoryFiles()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(state.filteredMemoryFiles) { file in
                            SelectableRow(isSelected: state.selectedMemoryFileID == file.id, action: {
                                state.selectedMemoryFileID = file.id
                                state.loadSelectedMemoryFile()
                            }) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(file.name)
                                        .font(.headline)
                                    Text(file.relativePath)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .frame(minWidth: 320)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(state.selectedMemoryFile?.relativePath ?? "未选择文件")
                        .font(.headline)
                        .lineLimit(1)
                    if state.memoryFileDirty {
                        Text("未保存")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    Button {
                        Task { await state.saveSelectedMemoryFile(sync: false) }
                    } label: {
                        Label("保存", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        Task { await state.saveSelectedMemoryFile(sync: true) }
                    } label: {
                        Label("保存并同步索引", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                }
                TextEditor(text: Binding(
                    get: { state.memoryFileContent },
                    set: {
                        state.memoryFileContent = $0
                        state.memoryFileDirty = true
                    }
                ))
                .font(.system(.body, design: .monospaced))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
            }
            .frame(minWidth: 560)
        }
        .padding(22)
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        ScrollView {
            SectionPanel(title: "默认范围", symbol: "slider.horizontal.3") {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                    GridRow { Text("Server"); TextField("", text: $state.serverURL).textFieldStyle(.roundedBorder) }
                    GridRow { Text("User ID"); TextField("", text: $state.userID).textFieldStyle(.roundedBorder) }
                    GridRow { Text("App ID"); TextField("", text: $state.appID).textFieldStyle(.roundedBorder) }
                    GridRow { Text("Project ID"); TextField("", text: $state.projectID).textFieldStyle(.roundedBorder) }
                    GridRow { Text("EverOS Root"); TextField("", text: $state.everosRoot).textFieldStyle(.roundedBorder) }
                    GridRow { Text("Memory Root"); TextField("", text: $state.memoryRoot).textFieldStyle(.roundedBorder) }
                }
                HStack {
                    Button {
                        state.openPath(state.everosRoot)
                    } label: {
                        Label("打开工程目录", systemImage: "folder")
                    }
                    Button {
                        state.openPath(state.memoryRoot)
                    } label: {
                        Label("打开记忆目录", systemImage: "externaldrive")
                    }
                }
                .padding(.top, 8)
            }
            .padding(22)
        }
    }
}

private struct ActivityLogView: View {
    @EnvironmentObject private var state: StudioState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Activity", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                Spacer()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(state.activity.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .frame(height: 118)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(Circle().fill(tint.opacity(0.15)))
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(.title3, weight: .bold))
                    .contentTransition(.numericText())
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .panelBackground(padding: 0)
    }
}

private struct QuickAction: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 38, height: 38)
                    .overlay(Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .panelBackground(padding: 0)
        .hoverLift()
    }
}

private struct SectionPanel<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.headline)
                Spacer()
            }
            content
        }
        .panelBackground()
    }
}

/// Generic tappable row for the result/project/file browsers — same
/// explicit-Button approach as `SidebarRow` instead of `List(selection:)`,
/// which turned out unreliable in this hand-assembled app bundle.
private struct SelectableRow<Content: View>: View {
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: Studio.smallCornerRadius, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : (isHovering ? Color.primary.opacity(0.05) : Color.clear))
        )
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
    }
}

private struct EmptyStateView: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
