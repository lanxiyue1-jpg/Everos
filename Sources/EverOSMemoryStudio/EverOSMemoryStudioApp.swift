import SwiftUI

@main
struct EverOSMemoryStudioApp: App {
    @StateObject private var state = StudioState()

    var body: some Scene {
        WindowGroup {
            StudioRootView()
                .environmentObject(state)
                .frame(minWidth: 1120, minHeight: 760)
                .task {
                    await state.bootstrap()
                }
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("检查 EverOS 服务") {
                    Task { await state.checkHealth() }
                }
                .keyboardShortcut("r", modifiers: [.command])

                Button("调取记忆到剪贴板") {
                    Task { await state.searchMemory(copyAfterSearch: true) }
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            }
            CommandMenu("导航") {
                ForEach(Array(StudioState.Tab.allCases.enumerated()), id: \.element) { index, tab in
                    Button(tab.title) {
                        state.selectedTab = tab
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command])
                }
            }
        }
    }
}
