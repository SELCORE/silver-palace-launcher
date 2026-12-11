// Launcher language.
//
// The launcher offers exactly the text languages Silver Palace itself supports (Epic Games Store listing: Korean,
// English, Japanese, Simplified Chinese, Traditional Chinese). It asks once on first launch; the preselected choice is
// the Mac's language when it is one of these, otherwise English. The choice is stored as this app's AppleLanguages,
// so every string (SwiftUI literals and String(localized:)) is read from the matching app/Localization/<code>.lproj.
// Changing it relaunches the app, because a bundle picks its localization when the app starts.
import SwiftUI
import AppKit

enum AppLanguage: String, CaseIterable, Identifiable {
    case ko, en, ja, zhHans = "zh-Hans", zhHant = "zh-Hant"
    var id: String { rawValue }

    /// Each language's name written in that language, as language pickers usually show them.
    var nativeName: String {
        switch self {
        case .ko: "한국어"
        case .en: "English"
        case .ja: "日本語"
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        }
    }

    /// The Mac's own language list (the global setting, not this app's override).
    static var systemPreferred: [String] {
        (CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String])
            ?? Locale.preferredLanguages
    }

    /// The Mac's first language mapped onto the supported list; English when it isn't one of them.
    static func systemDefault(_ preferred: [String] = systemPreferred) -> AppLanguage {
        guard let first = preferred.first?.lowercased() else { return .en }
        if first.hasPrefix("ko") { return .ko }
        if first.hasPrefix("ja") { return .ja }
        if first.hasPrefix("en") { return .en }
        if first.hasPrefix("zh") {
            let traditional = first.contains("hant") || first.hasSuffix("-tw") || first.hasSuffix("-hk") || first.hasSuffix("-mo")
            return traditional ? .zhHant : .zhHans
        }
        return .en
    }

    static let chosenKey = "launcherLanguage"
    /// What the user picked, or nil before the first-run question was answered.
    static var chosen: AppLanguage? {
        UserDefaults.standard.string(forKey: chosenKey).flatMap(AppLanguage.init(rawValue:))
    }
    /// The language the app's strings are being read in right now.
    static var current: AppLanguage {
        Bundle.main.preferredLocalizations.first.flatMap(AppLanguage.init(rawValue:)) ?? .en
    }

    /// Remembers the choice and makes it this app's language. True when the app must relaunch to show it.
    @discardableResult
    static func choose(_ l: AppLanguage) -> Bool {
        UserDefaults.standard.set(l.rawValue, forKey: chosenKey)
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        return l != current
    }

    /// Quits and reopens the launcher (a short-lived shell waits for this process to go away first).
    static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
                       Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
        try? p.run()
        NSApp.terminate(nil)
    }

    /// The first-run question, written in each language so it can be read before the language is chosen.
    var pickerTitle: String {
        switch self {
        case .ko: "런처 언어를 골라 주세요"
        case .en: "Choose the launcher language"
        case .ja: "ランチャーの言語を選んでください"
        case .zhHans: "请选择启动器语言"
        case .zhHant: "請選擇啟動器語言"
        }
    }
    var pickerNote: String {
        switch self {
        case .ko: "실버 팰리스가 지원하는 언어예요. 나중에 설정 > 고급에서 바꿀 수 있어요."
        case .en: "These are the languages Silver Palace supports. You can change this later in Settings > Advanced."
        case .ja: "Silver Palace が対応している言語です。あとから［設定］>［詳細］で変更できます。"
        case .zhHans: "以下是 Silver Palace 支持的语言。之后可以在“设置 > 高级”中更改。"
        case .zhHant: "以下是 Silver Palace 支援的語言。之後可以在「設定 > 進階」中變更。"
        }
    }
    var pickerContinue: String {
        switch self {
        case .ko: "계속"
        case .en: "Continue"
        case .ja: "続ける"
        case .zhHans: "继续"
        case .zhHant: "繼續"
        }
    }
    var pickerSystemTag: String {
        switch self {
        case .ko: "이 Mac의 언어"
        case .en: "This Mac's language"
        case .ja: "この Mac の言語"
        case .zhHans: "此 Mac 的语言"
        case .zhHant: "此 Mac 的語言"
        }
    }
}

/// First-run language question. Dark card over the launcher, readable without relying on the system appearance.
struct LanguagePicker: View {
    @State private var selection: AppLanguage = AppLanguage.chosen ?? AppLanguage.systemDefault()
    /// Called after the choice is stored, when no relaunch is needed.
    let done: () -> Void
    private let system = AppLanguage.systemDefault()

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: selection.pickerTitle)
                    .font(.system(size: 20, weight: .bold))
                Text(verbatim: selection.pickerNote)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 4) {
                    ForEach(AppLanguage.allCases) { l in
                        Button { selection = l } label: {
                            HStack(spacing: 10) {
                                Image(systemName: selection == l ? "largecircle.fill.circle" : "circle")
                                    .font(.system(size: 15))
                                    .foregroundStyle(selection == l ? Color(red: 0.96, green: 0.88, blue: 0.7) : .white.opacity(0.5))
                                Text(verbatim: l.nativeName).font(.system(size: 14, weight: selection == l ? .semibold : .regular))
                                Spacer()
                                if l == system {
                                    Text(verbatim: selection.pickerSystemTag)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(selection == l ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                    }
                }
                HStack {
                    Spacer()
                    Button {
                        if AppLanguage.choose(selection) { AppLanguage.relaunch() } else { done() }
                    } label: {
                        Text(verbatim: selection.pickerContinue)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.2))
                            .frame(width: 140, height: 38)
                            .background(LinearGradient(colors: [Color(red: 0.98, green: 0.95, blue: 0.85),
                                                                Color(red: 0.86, green: 0.79, blue: 0.62)],
                                                       startPoint: .top, endPoint: .bottom),
                                        in: RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(24)
            .frame(width: 400)
            .foregroundStyle(.white)
            .background(Color(red: 0.13, green: 0.115, blue: 0.19), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
        }
        .environment(\.colorScheme, .dark)
    }
}
