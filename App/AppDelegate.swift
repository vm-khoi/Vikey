import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var legacyStatusItem: NSStatusItem?
    private var legacyPopover: NSPopover?
    private var legacyLanguageObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // before anything else: no event tap, no windows, no focus taken (it runs while others use the Mac)
        if let dir = UserDefaults.standard.string(forKey: "emojiSelfTest") { EmojiSelfTest.run(dir: dir); return }
        if let dir = UserDefaults.standard.string(forKey: "renderMainWindow") { MainWindowProposals.run(dir: dir); return }
        if UserDefaults.standard.bool(forKey: "crashSelfTest") { fatalError("Vikey crash self-test") }   // -crashSelfTest YES
        #endif
        Migration.fromOpenKeyIfNeeded()
        // people who already use Vikey (permission granted) don't get the first-run guide on update
        if UserDefaults.standard.object(forKey: OnboardingView.doneKey) == nil && VikeyCore.isAccessibilityTrusted() {
            UserDefaults.standard.set(true, forKey: OnboardingView.doneKey)
        }
        AppState.shared.startIfPossible()
        if #unavailable(macOS 13.0) { installLegacyStatusItem() }
        _ = Updater.shared                     // starts Sparkle: daily update checks
        EmojiPicker.shared.install()
        CrashReporter.checkAtLaunch()          // after a crash: ask to send the report (never typed text)
        if UserDefaults.standard.bool(forKey: "showOnboarding") { OnboardingWindow.show() }   // -showOnboarding YES (screenshots)
        if UserDefaults.standard.bool(forKey: "showAbout") { AboutPanel.show() }             // -showAbout YES (screenshots)
        if UserDefaults.standard.bool(forKey: "showMain") { Windows.main.show() }           // -showMain YES (screenshots)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "forceDark") { NSApp.appearance = NSAppearance(named: .darkAqua) }   // screenshots
        #endif
        if UserDefaults.standard.bool(forKey: "showEmoji") {                                 // -showEmoji YES [-emojiQuery horse] (screenshots)
            EmojiPicker.shared.open()
            if let q = UserDefaults.standard.string(forKey: "emojiQuery") { EmojiPicker.shared.model.setRaw(q) }
        }
        // Opened by the user (not at login, minutes after boot): show the main window.
        if AppState.shared.isRunning && ProcessInfo.processInfo.systemUptime > 180 && !UserDefaults.standard.bool(forKey: "noWindowAtLaunch") {
            Windows.main.show()
        }

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            VikeyCore.frontmostAppChanged()
            MainActor.assumeIsolated { AppState.shared.frontAppChanged() }   // queue: .main
        }
        ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            VikeyCore.activeSpaceChanged()
        }
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            VikeyCore.stop()
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppState.shared.startIfPossible() }   // queue: .main
        }
    }

    /// macOS 12 has no SwiftUI MenuBarExtra, so host the same menu content in an AppKit status-item popover.
    @MainActor
    private func installLegacyStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = MenuBarIcon.image(vietnamese: AppState.shared.language == 1)
            button.target = self
            button.action = #selector(toggleLegacyPopover(_:))
            button.toolTip = "Vikey"
        }

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 260, height: 300)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarContent().environmentObject(AppState.shared)
        )
        legacyStatusItem = item
        legacyPopover = popover

        legacyLanguageObserver = NotificationCenter.default.addObserver(
            forName: .VikeyLanguageDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.legacyStatusItem?.button?.image =
                    MenuBarIcon.image(vietnamese: AppState.shared.language == 1)
            }
        }
    }

    @objc private func toggleLegacyPopover(_ sender: Any?) {
        guard let button = legacyStatusItem?.button, let popover = legacyPopover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    /// Opening Vikey again while it runs (Finder, Spotlight, Dock) shows the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if AppState.shared.needsOnboarding { OnboardingWindow.show() } else { Windows.main.show() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let observer = legacyLanguageObserver { NotificationCenter.default.removeObserver(observer) }
        VikeyCore.flushTypingLog()
    }
}
