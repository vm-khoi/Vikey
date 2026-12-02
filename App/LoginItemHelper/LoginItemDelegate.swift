import AppKit
import SwiftUI

@main
struct VikeyLoginHelperApp: App {
    @NSApplicationDelegateAdaptor(LoginItemDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class LoginItemDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // The helper lives at Contents/Library/LoginItems/VikeyLoginHelper.app.
        let mainAppURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: mainAppURL, configuration: configuration) { _, error in
            if let error {
                NSLog("Vikey login helper could not open the main app: \\(error)")
            }
            NSApp.terminate(nil)
        }
    }
}
