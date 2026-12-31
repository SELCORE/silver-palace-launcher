// 실버 팰리스 런처 (맥용, 비공식): silverctl.sh를 감싸는 SwiftUI 창.
// 화면은 화면마다, 하는 일(Runner)은 주제마다 파일이 따로 있어요: MainWindow.swift, Settings.swift, Setup.swift, Runner*.swift
import SwiftUI

/// 정식 앱과 베타 앱(Beta Silver Palace Launcher, 번들 ID 끝이 .beta, build-app.sh CHANNEL=beta). 베타 앱은 데이터 폴더를 따로 써요
/// (silverctl.sh가 처음 켤 때 정식 앱 폴더를 복제해요). 이름은 모든 언어에서 영어예요 (사용자 결정).
enum AppChannel {
    static let stableID = "io.github.selcore.silverpalace-launcher"
    static let isBeta = Bundle.main.bundleIdentifier?.hasSuffix(".beta") ?? false
    static let name = isBeta ? "Beta Silver Palace Launcher" : "Silver Palace Launcher"
    /// 내려받은 앱을 응용 프로그램 폴더로 옮기지 않고 열면 macOS가 읽기 전용 임시 경로(AppTranslocation)에서 켜요. 그러면 런처 업데이트가 앱을 못 바꿔요.
    static let translocated = Bundle.main.bundlePath.contains("/AppTranslocation/")
    static var home: URL {
        ProcessInfo.processInfo.environment["SILVER_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(name)")
    }
    /// 베타 앱을 처음 켜면 정식 앱에서 고른 언어 등을 가져와요. 복제한 데이터 폴더가 이미 설정을 마쳤으니 처음 설정 화면을 다시 띄우지 않아요.
    static func adoptStableDefaults() {
        guard isBeta, UserDefaults.standard.string(forKey: AppLanguage.chosenKey) == nil,
              let stable = UserDefaults(suiteName: stableID) else { return }
        for key in [AppLanguage.chosenKey, "menuBarIcon"] {
            if let v = stable.object(forKey: key) { UserDefaults.standard.set(v, forKey: key) }
        }
    }
}

@main
struct SilverPalaceLauncherApp: App {
    /// Has to stay the first property: everything below it is code that could be what crashes.
    private let started: Void = { if StartGuard().begin() { exit(0) } }()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject var r = Runner.shared
    @AppStorage("menuBarIcon") var menuBarIcon = true

    init() { AppChannel.adoptStableDefaults() }

    var body: some Scene {
        Window(Text(verbatim: AppChannel.name), id: "main") {   // 앱 이름은 모든 언어에서 영어 (사용자 결정)
            ContentView(r: r).firstRunSetup(r)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        MenuBarExtra(isInserted: $menuBarIcon) {
            MenuBarContent(r: r)
        } label: {
            // 게임 중에는 아이콘 옆에 지금 FPS, 온도, 게임 메모리 (설정 > 일반에서 끌 수 있어요)
            if let t = r.liveShort {
                HStack(spacing: 4) {
                    Image(systemName: r.hung ? "exclamationmark.triangle.fill" : "gamecontroller.fill")
                    Text(verbatim: t).monospacedDigit()
                }
            } else {
                Image(systemName: r.hung ? "exclamationmark.triangle.fill" : (r.gameRunning ? "gamecontroller.fill" : "gamecontroller"))
            }
        }
    }
}
