import SwiftUI

@main
struct VikeyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The status-item popover is hosted by AppDelegate on every supported macOS version.
        // Keeping a Settings scene gives the app a valid Scene without requiring macOS 13 MenuBarExtra.
        Settings { EmptyView() }
            .commands { appCommands }
    }

    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Giới thiệu về Vikey") { AboutPanel.show() }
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
