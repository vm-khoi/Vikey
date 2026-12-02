import AppKit
import Combine
import SwiftUI

/// App-wide state the menu bar and windows observe.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var language: Int = Int(VikeyCore.language())
    @Published private(set) var isRunning = false
    @Published var needsOnboarding = false
    /// Bumped when the app in front changes, so the menu bar re-reads the per-app auto switch toggle.
    @Published private(set) var frontAppTick = 0
    func frontAppChanged() { frontAppTick &+= 1 }

    private var permissionTimer: Timer?
    private var isSleeping = false

    private init() {
        NotificationCenter.default.addObserver(forName: .VikeyLanguageDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.language = Int(VikeyCore.language()) }
        }
    }

    /// Starts the keyboard core and keeps checking permission for the entire time Vikey is running.
    func startIfPossible() {
        updateAccessibilityState()
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.updateAccessibilityState() }
        }
    }

    func suspendForSleep() {
        isSleeping = true
        VikeyCore.stop()
        isRunning = false
    }

    func resumeAfterSleep() {
        isSleeping = false
        updateAccessibilityState()
    }

    private func updateAccessibilityState() {
        guard !isSleeping else { return }

        guard VikeyCore.isAccessibilityTrusted() else {
            if VikeyCore.isRunning() { VikeyCore.stop() }
            if isRunning || !needsOnboarding {
                isRunning = false
                needsOnboarding = true
                OnboardingWindow.show()
            }
            return
        }

        if VikeyCore.isRunning() {
            isRunning = true
            needsOnboarding = false
            language = Int(VikeyCore.language())
            return
        }

        guard VikeyCore.start() else {
            isRunning = false
            if !needsOnboarding {
                needsOnboarding = true
                OnboardingWindow.show()
            }
            return
        }

        isRunning = true
        needsOnboarding = false
        language = Int(VikeyCore.language())
    }

    func setLanguage(_ value: Int) {
        VikeyCore.setLanguageByUser(Int32(value))
        language = Int(VikeyCore.language())
    }

    func toggleLanguage() { setLanguage(language == 1 ? 0 : 1) }
}

extension Notification.Name {
    static let VikeyLanguageDidChange = Notification.Name(rawValue: "VikeyLanguageDidChange")
}
