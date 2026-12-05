import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var languageObserver: NSObjectProtocol?
    private var activationObserver: NSObjectProtocol?
    private weak var languageMenuItem: NSMenuItem?
    private weak var frontAppMenuItem: NSMenuItem?
    private var frontmostAppBundleID: String?
    private var frontmostAppName: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // before anything else: no event tap, no windows, no focus taken (it runs while others use the Mac)
        if let dir = UserDefaults.standard.string(forKey: "emojiSelfTest") { EmojiSelfTest.run(dir: dir); return }
        if let dir = UserDefaults.standard.string(forKey: "renderMainWindow") { MainWindowProposals.run(dir: dir); return }
        if UserDefaults.standard.bool(forKey: "crashSelfTest") { fatalError("Vikey crash self-test") }   // -crashSelfTest YES
        #endif
        Preferences.removeLegacyTypingLogData()
        Migration.fromOpenKeyIfNeeded()
        // people who already use Vikey (permission granted) don't get the first-run guide on update
        if UserDefaults.standard.object(forKey: OnboardingView.doneKey) == nil && VikeyCore.isAccessibilityTrusted() {
            UserDefaults.standard.set(true, forKey: OnboardingView.doneKey)
        }
        AppState.shared.startIfPossible()
        rememberFrontmostApplication(NSWorkspace.shared.frontmostApplication)
        installStatusMenu()
        DispatchQueue.main.async { [weak self] in self?.removeFullScreenMenuItems() }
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
        activationObserver = ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] notification in
            VikeyCore.frontmostAppChanged()
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Use the app carried by the activation notification. frontmostApplication can
                // already be Vikey when its own window activates, which would leave the old
                // app name stuck in the menu.
                let activatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    ?? notification.object as? NSRunningApplication
                    ?? NSWorkspace.shared.frontmostApplication
                self.rememberFrontmostApplication(activatedApp)
                self.refreshFrontAppMenuItem()
                AppState.shared.frontAppChanged()
            }
        }
        ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            VikeyCore.activeSpaceChanged()
        }
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppState.shared.suspendForSleep() }   // queue: .main
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppState.shared.resumeAfterSleep() }   // queue: .main
        }
    }

    /// Install a native AppKit menu on the menu-bar status item.
    @MainActor
    private func installStatusMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarIcon.image(vietnamese: AppState.shared.language == 1)
        item.button?.toolTip = "Vikey"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
        statusMenu = menu
        languageObserver = NotificationCenter.default.addObserver(forName: .VikeyLanguageDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.statusItem?.button?.image = MenuBarIcon.image(vietnamese: AppState.shared.language == 1)
                self.refreshLanguageMenuItem()
            }
        }
    }

    private func rememberFrontmostApplication(_ app: NSRunningApplication?) {
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        frontmostAppBundleID = app.bundleIdentifier
        frontmostAppName = app.localizedName ?? app.bundleIdentifier
    }

    @MainActor
    func menuNeedsUpdate(_ menu: NSMenu) {
        // The status-item menu can be opened without activating Vikey. Refresh here as well
        // as on workspace notifications so the label always reflects the app the user was
        // working in immediately before opening the menu.
        rememberFrontmostApplication(NSWorkspace.shared.frontmostApplication)
        menu.removeAllItems()
        let languageItem = NSMenuItem(title: currentLanguageTitle, action: #selector(toggleLanguage(_:)), keyEquivalent: "")
        languageItem.target = self
        languageMenuItem = languageItem
        menu.addItem(languageItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Mở Vikey", action: #selector(openMainWindow(_:)), keyEquivalent: ""))
        let enabled = UserDefaults.standard.integer(forKey: PrefKey.autoSwitch) == 1
        let autoItem = NSMenuItem(title: "Tự chuyển Anh/Việt", action: #selector(toggleAutoSwitch(_:)), keyEquivalent: "")
        autoItem.target = self
        autoItem.state = enabled ? .on : .off
        menu.addItem(autoItem)
        let appItem = NSMenuItem(title: "", action: #selector(toggleAutoSwitchForFrontApp(_:)), keyEquivalent: "")
        appItem.target = self
        frontAppMenuItem = appItem
        menu.addItem(appItem)
        refreshFrontAppMenuItem()
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Hướng dẫn", action: #selector(openGuide(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Giới thiệu", action: #selector(openAbout(_:)), keyEquivalent: ""))
        let quitItem = NSMenuItem(title: "Thoát", action: #selector(quit(_:)), keyEquivalent: "")
        menu.addItem(quitItem)
        for item in menu.items where item.action != nil { item.target = self }
    }

    @MainActor @objc private func toggleLanguage(_ sender: NSMenuItem) {
        AppState.shared.toggleLanguage()
    }

    @MainActor @objc private func openMainWindow(_ sender: NSMenuItem) {
        // A short delay lets AppKit finish the status-menu tracking loop before changing
        // Vikey's activation policy and presenting a normal application window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            Task { @MainActor in Windows.main.show() }
        }
    }
    @objc private func toggleAutoSwitch(_ sender: NSMenuItem) {
        let enabled = UserDefaults.standard.integer(forKey: PrefKey.autoSwitch) == 1
        UserDefaults.standard.set(enabled ? 0 : 1, forKey: PrefKey.autoSwitch)
        Preferences.apply()
        statusMenu?.update()
    }
    @MainActor @objc private func toggleAutoSwitchForFrontApp(_ sender: NSMenuItem) {
        guard let bundleID = frontmostAppBundleID else { return }
        if ExcludedApps.all.contains(bundleID) { ExcludedApps.remove(bundleID) } else { ExcludedApps.add(bundleID) }
        AppState.shared.frontAppChanged()
        refreshFrontAppMenuItem()
    }
    @MainActor @objc private func openGuide(_ sender: NSMenuItem) { OnboardingWindow.show() }
    @MainActor @objc private func openAbout(_ sender: NSMenuItem) { AboutPanel.show() }
    @MainActor @objc private func quit(_ sender: NSMenuItem) { NSApp.terminate(nil) }
    /// Remove the standard macOS full-screen command and its Fn-F shortcut.
    private func removeFullScreenMenuItems() {
        guard let mainMenu = NSApp.mainMenu else { return }
        let fullScreenAction = #selector(NSWindow.toggleFullScreen(_:))
        for topItem in mainMenu.items {
            guard let submenu = topItem.submenu else { continue }
            let items = submenu.items.filter {
                $0.action == fullScreenAction ||
                ($0.keyEquivalent.lowercased() == "f" && $0.keyEquivalentModifierMask.contains(.function))
            }
            for item in items { submenu.removeItem(item) }
        }
    }

    /// Opening Vikey again while it runs (Finder, Spotlight, Dock) shows the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if AppState.shared.needsOnboarding { OnboardingWindow.show() } else { Windows.main.show() }
        return false
    }

    @MainActor
    private var currentLanguageTitle: String {
        AppState.shared.language == 1 ? "Tiếng Việt" : "English"
    }

    @MainActor
    private func refreshLanguageMenuItem() {
        languageMenuItem?.title = currentLanguageTitle
    }

    @MainActor
    private func refreshFrontAppMenuItem() {
        guard let item = frontAppMenuItem else { return }
        item.title = "Tự chuyển ở \(frontmostAppName ?? "ứng dụng này")"
        if let bundleID = frontmostAppBundleID {
            item.isEnabled = true
            item.state = ExcludedApps.all.contains(bundleID) ? .off : .on
        } else {
            item.isEnabled = false
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let observer = languageObserver { NotificationCenter.default.removeObserver(observer) }
        if let observer = activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
}
