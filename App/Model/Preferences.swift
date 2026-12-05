import Foundation
import ServiceManagement
import CoreServices

/// UserDefaults keys shared with the keyboard core (VikeyCore.mm reads them in VKLoadSettings).
enum PrefKey {
    static let spelling = "Spelling"
    static let restoreIfInvalid = "RestoreIfInvalidWord"
    static let modernOrthography = "ModernOrthography"
    static let useMacro = "UseMacro"
    static let macroInEnglish = "UseMacroInEnglishMode"
    static let autoCapsMacro = "vAutoCapsMacro"
    static let smartSwitch = "UseSmartSwitchKey"
    static let smartSwitchPerSite = "SmartSwitchPerSite"
    static let autoSwitch = "AutoSwitchByTyping"
    static let pauseAfterManual = "PauseAutoAfterManual"
    static let hotkey = "SwitchKeyStatus"
    static let teencode = "Teencode"
    static let telexStyle = "TelexStyle"   // D56: 0 Telex, 1 Simple Telex 1, 2 Simple Telex 2
    static let excludedApps = "ExcludedApps"   // bundle ids Vikey stays out of (array of String)
    static let mainTab = "MainWindowTab"   // the main window's tab
}

/// Defaults every setting starts with (registered so @AppStorage and the core agree).
enum Preferences {
    /// Remove the retired debug typing log and its persisted settings from older versions.
    static func removeLegacyTypingLogData() {
        let defaults = UserDefaults.standard
        ["TypingLogKeys", "TypingLogEnabled", "TypingLogStats"].forEach { defaults.removeObject(forKey: $0) }
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let directory = support.appendingPathComponent("Vikey", isDirectory: true)
        for name in ["typing-log.jsonl", "typing-log.1.jsonl"] {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    static func register() {
        UserDefaults.standard.register(defaults: [
            PrefKey.spelling: 1, PrefKey.restoreIfInvalid: 1, PrefKey.modernOrthography: 1,
            PrefKey.useMacro: 1, PrefKey.macroInEnglish: 1, PrefKey.autoCapsMacro: 0,
            PrefKey.smartSwitch: 1, PrefKey.smartSwitchPerSite: false, PrefKey.autoSwitch: 1, PrefKey.pauseAfterManual: 1,
            PrefKey.hotkey: Hotkey.defaultValue,
            PrefKey.teencode: 1, PrefKey.telexStyle: 0, PrefKey.mainTab: "general",
            PrefKey.excludedApps: ExcludedApps.defaults,
        ])
    }

    /// Call after changing a setting so the keyboard core picks it up.
    static func apply() { VikeyCore.reloadSettings() }
}

enum LaunchAtLogin {
    private static let legacyHelperIdentifier = "com.devuap.vikey.loginhelper"
    private static let legacyEnabledKey = "LaunchAtLoginLegacyEnabled"

    static var isSupported: Bool { true }

    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return UserDefaults.standard.bool(forKey: legacyEnabledKey)
    }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        if #available(macOS 13.0, *) {
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                return on
                    ? SMAppService.mainApp.status == .enabled
                    : SMAppService.mainApp.status != .enabled
            } catch {
                NSLog("Vikey: launch at login change failed: %@", String(describing: error))
                return false
            }
        }

        if on {
            let helperURL = Bundle.main.bundleURL
                .appendingPathComponent("Contents/Library/LoginItems", isDirectory: true)
                .appendingPathComponent("VikeyLoginHelper.app", isDirectory: true)
            guard FileManager.default.fileExists(atPath: helperURL.path),
                  let helperBundle = Bundle(url: helperURL),
                  helperBundle.bundleIdentifier == legacyHelperIdentifier,
                  let executable = helperBundle.executableURL,
                  FileManager.default.isExecutableFile(atPath: executable.path) else {
                NSLog("Vikey: embedded login helper is missing or invalid at %@", helperURL.path)
                return false
            }

            let registration = LSRegisterURL(helperURL as CFURL, true)
            guard registration == noErr else {
                NSLog("Vikey: could not register login helper with Launch Services (%d)", registration)
                return false
            }
        }

        let changed = SMLoginItemSetEnabled(legacyHelperIdentifier as CFString, on)
        guard changed else {
            NSLog("Vikey: legacy launch at login change failed")
            return false
        }
        UserDefaults.standard.set(on, forKey: legacyEnabledKey)
        return true

    }
}
