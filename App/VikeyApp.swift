import SwiftUI

@main
struct VikeyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState.shared

    var body: some Scene {
        if #available(macOS 13.0, *) {
            MenuBarExtra {
                MenuBarContent()
                    .environmentObject(state)
            } label: {
                Image(nsImage: MenuBarIcon.image(vietnamese: state.language == 1))
            }
            .commands { appCommands }
        } else {
            // AppDelegate installs an equivalent NSStatusItem + popover on macOS 12.
            WindowGroup { EmptyView() }
                .commands { appCommands }
        }
    }

    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Giới thiệu về Vikey") { AboutPanel.show() }   // with the credits
            Button("Ghi nhận…") { Windows.acknowledgements.show() }
            Button("Kiểm tra cập nhật…") { Updater.shared.checkForUpdates() }
            Divider()
            DebugMenu()
        }
        CommandGroup(replacing: .appSettings) {
            Button("Mở Vikey…") { Windows.main.show() }
                .keyboardShortcut(",")
        }
    }
}
