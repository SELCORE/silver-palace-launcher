// Launcher language.
//
// The launcher offers exactly the text languages Silver Palace itself ships: the game folder has one
// <Language>Text-WindowsClient.pak per language, and the official launcher's template lists the same twelve codes
// (zh_CN zh_TW en_US ja_JP ko_KR th_TH fr_FR de_DE es_LA ru_RU pt_BR id_ID). On first launch
// it follows the Mac: macOS picks the first of the Mac's languages that is one of these, otherwise English. The setup
// card (Setup.swift) and Settings can change it. The choice is stored as this app's AppleLanguages, so every string (SwiftUI literals and String(localized:)) is read from the matching
// app/Localization/<code>.lproj, whose keys are the Korean source strings. Changing it relaunches the app, because a
// bundle picks its localization when the app starts.
import SwiftUI
import AppKit

enum AppLanguage: String, CaseIterable, Identifiable {
    case korean = "ko", english = "en", japanese = "ja", chineseSimplified = "zh-Hans", chineseTraditional = "zh-Hant"
    case thai = "th", french = "fr", german = "de", spanish = "es", russian = "ru", portuguese = "pt-BR"
    case indonesian = "id"
    var id: String { rawValue }

    /// Each language's name written in that language, as language pickers usually show them.
    var nativeName: String {
        switch self {
        case .korean: "한국어"  // l10n: ignore (shown verbatim)
        case .english: "English"
        case .japanese: "日本語"
        case .chineseSimplified: "简体中文"
        case .chineseTraditional: "繁體中文"
        case .thai: "ไทย"
        case .french: "Français"
        case .german: "Deutsch"
        case .spanish: "Español"
        case .russian: "Русский"
        case .portuguese: "Português (Brasil)"
        case .indonesian: "Bahasa Indonesia"
        }
    }

    /// The code the official launcher's template/manifest.json uses for this language.
    var officialCode: String {
        switch self {
        case .korean: "ko_KR"
        case .english: "en_US"
        case .japanese: "ja_JP"
        case .chineseSimplified: "zh_CN"
        case .chineseTraditional: "zh_TW"
        case .thai: "th_TH"
        case .french: "fr_FR"
        case .german: "de_DE"
        case .spanish: "es_LA"
        case .russian: "ru_RU"
        case .portuguese: "pt_BR"
        case .indonesian: "id_ID"
        }
    }

    /// Maps a language code (en-US, zh-Hant-TW, pt_PT, ...) onto the supported list. Nil when it isn't one of them.
    /// Regional variants count as their language: the game has one Spanish and one Portuguese.
    static func matching(_ code: String) -> AppLanguage? {
        let c = code.lowercased().replacingOccurrences(of: "_", with: "-")
        if c.hasPrefix("zh") {
            let traditional = c.contains("hant") || c.hasSuffix("-tw") || c.hasSuffix("-hk") || c.hasSuffix("-mo")
            return traditional ? .chineseTraditional : .chineseSimplified
        }
        switch c.prefix(while: { $0 != "-" }) {
        case "ko": return .korean
        case "en": return .english
        case "ja": return .japanese
        case "th": return .thai
        case "fr": return .french
        case "de": return .german
        case "es": return .spanish
        case "ru": return .russian
        case "pt": return .portuguese
        case "id", "in": return .indonesian
        default: return nil
        }
    }

    static let chosenKey = "launcherLanguage"
    /// What the user picked or started with, or nil before the setup card was answered.
    static var chosen: AppLanguage? {
        UserDefaults.standard.string(forKey: chosenKey).flatMap(AppLanguage.init(rawValue:))
    }
    /// The language the app's strings are being read in right now.
    static var current: AppLanguage {
        Bundle.main.preferredLocalizations.first.flatMap(matching) ?? .english
    }

    /// Remembers the choice and makes it this app's language. True when the app must relaunch to show it.
    @discardableResult
    static func choose(_ l: AppLanguage) -> Bool {
        UserDefaults.standard.set(l.rawValue, forKey: chosenKey)
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        return l != current
    }

    /// Whether the game's text language follows the launcher's (Settings > Launcher, on by default).
    static let followGameKey = "gameLanguageFollows"
    static var followsGame: Bool { UserDefaults.standard.object(forKey: followGameKey) as? Bool ?? true }

    /// Quits and reopens the launcher (a short-lived shell waits for this process to go away first).
    @MainActor static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
                       Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
        guard Missed.log("start the helper that reopens the launcher", p.run) else { return }   // stay open: nothing would bring it back
        Runner.quit()
    }

}

/// Settings row for changing the language later. Picking another one relaunches the launcher.
struct LanguageSettingRow: View {
    @State private var selection = AppLanguage.current
    var body: some View {
        Picker("런처 언어", selection: $selection) {
            ForEach(AppLanguage.allCases) { l in Text(verbatim: l.nativeName).tag(l) }
        }
        .onChange(of: selection) { _, l in
            if AppLanguage.choose(l) { AppLanguage.relaunch() }
        }
    }
}
