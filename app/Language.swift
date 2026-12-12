// Launcher language.
//
// The launcher offers exactly the text languages Silver Palace itself ships: the game folder has one
// <Language>Text-WindowsClient.pak per language, and the official launcher's template lists the same twelve codes
// (zh_CN zh_TW en_US ja_JP ko_KR th_TH fr_FR de_DE es_LA ru_RU pt_BR id_ID). It asks once on first launch; the
// preselected choice is the Mac's language when it is one of these, otherwise English. The choice is stored as this
// app's AppleLanguages, so every string (SwiftUI literals and String(localized:)) is read from the matching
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

    /// The Mac's own language list (the global setting, not this app's override).
    static var systemPreferred: [String] {
        (CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String])
            ?? Locale.preferredLanguages
    }

    /// The Mac's first language when the game supports it, otherwise English.
    static func systemDefault(_ preferred: [String] = systemPreferred) -> AppLanguage {
        preferred.first.flatMap(matching) ?? .english
    }

    static let chosenKey = "launcherLanguage"
    /// What the user picked, or nil before the first-run question was answered.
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
        if followsGame { syncGame(l) }
        UserDefaults.standard.set(l.rawValue, forKey: chosenKey)
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        return l != current
    }

    /// Whether the game's text language follows the launcher's (Settings > Launcher, on by default).
    static let followGameKey = "gameLanguageFollows"
    static var followsGame: Bool { UserDefaults.standard.object(forKey: followGameKey) as? Bool ?? true }
    /// Tells silverctl which text language the game should use (nil: leave the game's own choice alone). silverctl
    /// changes the game's settings cache right away when the game is closed, otherwise at the next Game Start.
    /// Waits for it, because choosing a language relaunches the app right after.
    static func syncGame(_ l: AppLanguage?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [Bundle.main.path(forResource: "silverctl", ofType: "sh") ?? FileManager.default.currentDirectoryPath + "/silverctl.sh",
                       "set", "game_lang", l?.officialCode ?? ""]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit() } catch {}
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

    // The first-run question is written in every language, so it reads right before any language is chosen.
    // Its Settings path matches the tab names in each Localizable.strings.
    var pickerTitle: String {
        switch self {
        case .korean: "런처 언어를 골라 주세요"  // l10n: ignore (shown verbatim)
        case .english: "Choose the launcher language"
        case .japanese: "ランチャーの言語を選んでください"
        case .chineseSimplified: "请选择启动器语言"
        case .chineseTraditional: "請選擇啟動器語言"
        case .thai: "เลือกภาษาของลันเชอร์"
        case .french: "Choisissez la langue du lanceur"
        case .german: "Wähle die Sprache des Launchers"
        case .spanish: "Elige el idioma del lanzador"
        case .russian: "Выберите язык лаунчера"
        case .portuguese: "Escolha o idioma do launcher"
        case .indonesian: "Pilih bahasa launcher"
        }
    }
    var pickerNote: String {
        switch self {
        case .korean: "실버 팰리스가 지원하는 언어예요. 나중에 설정 > 런처에서 바꿀 수 있어요."  // l10n: ignore (shown verbatim)
        case .english: "These are the languages Silver Palace supports. You can change this later in Settings > Launcher."
        case .japanese: "Silver Palace が対応している言語です。あとから［設定］>［ランチャー］で変更できます。"
        case .chineseSimplified: "以下是 Silver Palace 支持的语言。之后可以在“设置 > 启动器”中更改。"
        case .chineseTraditional: "以下是 Silver Palace 支援的語言。之後可以在「設定 > 啟動器」中變更。"
        case .thai: "ภาษาเหล่านี้คือภาษาที่ Silver Palace รองรับ เปลี่ยนภายหลังได้ที่ การตั้งค่า > ลันเชอร์"
        case .french: "Ce sont les langues prises en charge par Silver Palace. Vous pourrez changer de langue plus tard dans Réglages > Lanceur."
        case .german: "Das sind die Sprachen, die Silver Palace unterstützt. Du kannst die Sprache später unter Einstellungen > Launcher ändern."
        case .spanish: "Estos son los idiomas que admite Silver Palace. Puedes cambiar el idioma más tarde en Configuración > Lanzador."
        case .russian: "Это языки, которые поддерживает Silver Palace. Язык можно изменить позже в разделе «Настройки > Лаунчер»."
        case .portuguese: "Estes são os idiomas compatíveis com Silver Palace. Você pode mudar o idioma depois em Ajustes > Launcher."
        case .indonesian: "Ini adalah bahasa yang didukung Silver Palace. Anda dapat mengubah bahasa nanti di Pengaturan > Launcher."
        }
    }
    var pickerContinue: String {
        switch self {
        case .korean: "계속"  // l10n: ignore (shown verbatim)
        case .english: "Continue"
        case .japanese: "続ける"
        case .chineseSimplified: "继续"
        case .chineseTraditional: "繼續"
        case .thai: "ดำเนินการต่อ"
        case .french: "Continuer"
        case .german: "Weiter"
        case .spanish: "Continuar"
        case .russian: "Продолжить"
        case .portuguese: "Continuar"
        case .indonesian: "Lanjutkan"
        }
    }
    var pickerSystemTag: String {
        switch self {
        case .korean: "이 Mac의 언어"  // l10n: ignore (shown verbatim)
        case .english: "This Mac's language"
        case .japanese: "この Mac の言語"
        case .chineseSimplified: "此 Mac 的语言"
        case .chineseTraditional: "此 Mac 的語言"
        case .thai: "ภาษาของ Mac เครื่องนี้"
        case .french: "Langue de ce Mac"
        case .german: "Sprache dieses Macs"
        case .spanish: "Idioma de esta Mac"
        case .russian: "Язык этого Mac"
        case .portuguese: "Idioma deste Mac"
        case .indonesian: "Bahasa Mac ini"
        }
    }
}

/// First-run language question. Dark card over the launcher, readable without relying on the system appearance.
struct LanguagePicker: View {
    @State private var selection: AppLanguage = AppLanguage.chosen ?? AppLanguage.systemDefault()
    /// Called after the choice is stored, when no relaunch is needed.
    let done: () -> Void
    private let system = AppLanguage.systemDefault()
    private let accent = Color(red: 0.96, green: 0.88, blue: 0.7)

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
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 4) {
                    ForEach(AppLanguage.allCases) { l in cell(l) }
                }
                HStack {
                    Spacer()
                    Button {
                        if AppLanguage.choose(selection) { AppLanguage.relaunch() } else { done() }
                    } label: {
                        Text(verbatim: selection.pickerContinue)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.2))
                            .frame(width: 150, height: 38)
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
            .frame(width: 500)
            .foregroundStyle(.white)
            .background(Color(red: 0.13, green: 0.115, blue: 0.19), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
        }
        .environment(\.colorScheme, .dark)
    }

    func cell(_ l: AppLanguage) -> some View {
        Button { selection = l } label: {
            HStack(spacing: 10) {
                Image(systemName: selection == l ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(selection == l ? accent : .white.opacity(0.5))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: l.nativeName)
                        .font(.system(size: 14, weight: selection == l ? .semibold : .regular))
                        .lineLimit(1)
                    if l == system {
                        Text(verbatim: selection.pickerSystemTag)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(selection == l ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

/// Shows the language question over the launcher until it has been answered once.
struct FirstRunLanguage: ViewModifier {
    @State private var asking = AppLanguage.chosen == nil
    func body(content: Content) -> some View {
        content.overlay {
            if asking { LanguagePicker { asking = false } }
        }
    }
}

extension View {
    func firstRunLanguage() -> some View { modifier(FirstRunLanguage()) }
}

/// Settings row for changing the language later. Picking another one relaunches the launcher.
struct LanguageSettingRow: View {
    @State private var selection = AppLanguage.current
    @AppStorage("gameLanguageFollows") private var followGame = true   // AppLanguage.followGameKey
    var body: some View {
        Picker("런처 언어", selection: $selection) {
            ForEach(AppLanguage.allCases) { l in Text(verbatim: l.nativeName).tag(l) }
        }
        .onChange(of: selection) { _, l in
            if AppLanguage.choose(l) { AppLanguage.relaunch() }
        }
        Toggle("게임 언어도 같이 바꾸기", isOn: $followGame)
            .onChange(of: followGame) { _, on in AppLanguage.syncGame(on ? AppLanguage.current : nil) }
    }
}
