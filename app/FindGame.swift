import SwiftUI

/// A Silver Palace folder another app already downloaded (silverctl find-games). Read only until the user brings it in.
struct FoundGame: Identifiable {
    let kind: String, bytes: Int64, path: String
    var id: String { path }
    /// "found=<kind>|<bytes>|<path>"
    init?(line: Substring) {
        guard line.hasPrefix("found=") else { return nil }
        let f = line.dropFirst(6).split(separator: "|", maxSplits: 2).map(String.init)
        guard f.count == 3, let n = Int64(f[1]) else { return nil }
        kind = f[0]; bytes = n; path = f[2]
    }
    var title: String {
        switch kind {
        case "crossover": "CrossOver"
        case "whisky": "Whisky"
        case "wine": "Wine"
        case "launcher": String(localized: "다른 Silver Palace Launcher")
        case "wrapper": (path.components(separatedBy: ".app/").first.map { ($0 as NSString).lastPathComponent }) ?? "Wine"
        case "disk": path.split(separator: "/").dropFirst().first.map(String.init) ?? path   // /Volumes/<이름>/…
        default: ((path as NSString).deletingLastPathComponent as NSString).lastPathComponent
        }
    }
}

extension Runner {
    /// 다른 앱에 받아 둔 게임을 찾아요. all이면 Whisky 보관함과 외장 디스크까지 봐서 macOS가 허락을 물을 수 있어요: 사용자가 단추를 누른 때만요.
    func findGames(all: Bool, then: @escaping ([FoundGame]) -> Void) {
        run(["find-games"] + (all ? ["--all"] : []), quiet: true) { out, _ in
            then(out.split(whereSeparator: \.isNewline).compactMap(FoundGame.init(line:)))
        }
    }
    /// 게임이 아직 없을 때 런처를 열면 한 번: 허락 없이 볼 수 있는 곳만 보고, 찾으면 새로 받기 전에 알려요. 같은 폴더는 한 번만 알려요.
    func offerFoundGame() {
        guard game.isEmpty, !homeMissing, !downloading else { return }
        findGames(all: false) { found in
            let key = "offeredGame", d = UserDefaults.standard
            guard let g = found.first, d.string(forKey: key) != g.path, self.game.isEmpty, !self.busy, self.notice == nil else { return }
            d.set(g.path, forKey: key)
            self.showNotice(String(localized: "\(g.title)에 받아 둔 실버 팰리스가 있어요 (\(Fmt.bytes(g.bytes))). 가져오면 게임을 처음부터 다시 받지 않아도 돼요. 원래 있던 것은 그대로 둬요."),
                            actions: [(title: String(localized: "가져오기"), run: { self.importGame(g.path) })])
        }
    }
    /// 필요하면 게임 실행 도구부터 준비하고, 게임을 가져온 다음, 공식 실행기가 없으면 그것도 설치해요.
    func importGame(_ path: String) {
        guard !busy else { return }
        let bring = {
            self.run(["link-game", path]) { out, ok in
                guard ok, out.contains("imported=1") else { return }
                self.refresh {
                    if self.launcher.isEmpty { self.run(["get-game", "--force"]) { _, ok in if ok { self.tellWhereGameIs() } } }
                    else { self.tellWhereGameIs() }
                }
            }
        }
        if wineReady { bring() } else { run(["setup"] + licenseArgs) { _, ok in if ok { bring() } } }
    }
    /// 공식 실행기는 우리가 놓은 폴더를 스스로 알지 못할 수 있어요. 게임찾기에서 한 번 골라 주면 돼요.
    private func tellWhereGameIs() {
        showNotice(String(localized: "게임을 가져왔어요. 공식 실행기가 게임을 다시 받으라고 하면 받지 말고, 그 창의 ‘게임찾기’를 눌러 C:\\Games\\SilverPalace 폴더를 골라 주세요."),
                   action: String(localized: "실행기 보기")) { self.launcherWindow(true) }
    }

    /// 지워도 되는데 macOS가 아직 잡고 있는 공간 (타임머신 로컬 스냅샷, 캐시). Finder는 빈 공간으로 보여 주지만 공식 실행기는 치지 않아요.
    var heldSpace: Int64 {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let home = status["home"], let v = try? URL(fileURLWithPath: home).resolvingSymlinksInPath().resourceValues(forKeys: keys),
              let free = v.volumeAvailableCapacity, let real = v.volumeAvailableCapacityForImportantUsage else { return 0 }   // APFS가 아니면 0이 와요
        return max(0, real - Int64(free))
    }
    /// 공간이 왜 모자란지 한두 문장. 1GB가 안 되면 말하지 않아요.
    func heldSpaceText(snapshots: Int = 0) -> String {
        let held = heldSpace
        guard held >= 1_000_000_000 || snapshots > 0 else { return "" }
        let what = held >= 1_000_000_000
            ? String(localized: "macOS가 지워도 되는 파일로 \(Fmt.bytes(held))를 더 잡고 있어요. Finder는 이만큼도 빈 공간으로 보여 주지만 공식 실행기는 치지 않아요.") : ""
        let snaps = snapshots > 0
            ? String(localized: "타임머신 스냅샷이 \(snapshots)개 남아 있어요. 디스크 유틸리티의 보기 > APFS 스냅샷 보기에서 지울 수 있어요.") : ""
        return " " + [what, snaps].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// 받아 둔 게임 찾기: 찾은 폴더 목록, 가져오기, 직접 고르기
struct FindGameSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) private var dismiss
    @State private var found: [FoundGame]?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("받아 둔 게임 찾기").font(.system(size: 15, weight: .semibold))
            Text("CrossOver, Whisky, 다른 Wine 앱과 연결된 외장 디스크를 봐요. macOS가 접근을 허락할지 물으면 허용해 주세요. 게임은 복사해 오고 원래 있던 것은 그대로 둬요.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !r.game.isEmpty {
                Label("이미 게임이 깔려 있어요. 가져와도 지금 쓰는 게임이 그대로 켜질 수 있어요.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(spacing: 8) {
                    if let found {
                        ForEach(found) { g in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: "\(g.title) · \(Fmt.bytes(g.bytes))").font(.system(size: 13, weight: .semibold))
                                    Text(verbatim: g.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(Text(verbatim: g.path))
                                }
                                Spacer()
                                Button("가져오기") { dismiss(); r.importGame(g.path) }.disabled(r.busy || r.gameRunning)
                            }
                            .padding(10).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
                        }
                        if found.isEmpty { Text("다 받아 둔 게임을 찾지 못했어요. 폴더를 알면 직접 골라 주세요.").font(.system(size: 12.5)) }
                    } else {
                        ProgressView().controlSize(.small)
                        Text("찾는 중이에요. 외장 디스크가 크면 1분쯤 걸려요.").font(.system(size: 12))
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            HStack {
                Button("폴더 직접 고르기…") { dismiss(); r.linkGame() }.disabled(r.busy || r.gameRunning)
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 340)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
        .environment(\.colorScheme, .dark)
        .onAppear { r.findGames(all: true) { found = $0 } }
    }
}
