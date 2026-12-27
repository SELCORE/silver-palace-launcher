// Snapshots of the Windows folder and settings (silverctl snapshot), moving the data folder to an external SSD
// (silverctl move-check / move-home) and the banner that says the game is drawn with DXMT.

import AppKit
import SwiftUI

// MARK: - Snapshots

/// One line of `silverctl snapshots`: "snapshot=<id>|<kind>|<when>|<game>|<wine>|<usable 1/0>"
struct SnapshotItem: Identifiable, Equatable {
    let id, kind, game, wine: String
    let when: Date
    let usable: Bool
    init?(line: String) {
        guard line.hasPrefix("snapshot=") else { return nil }
        let f = line.dropFirst(9).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 6, let t = Double(f[2]) else { return nil }
        id = f[0]; kind = f[1]; when = Date(timeIntervalSince1970: t); game = f[3]; wine = f[4]; usable = f[5] == "1"
    }
    var title: String {
        switch kind {
        case "patch": String(localized: "게임 업데이트 전")
        case "wine": String(localized: "Wine 바꾸기 전")
        case "undo": String(localized: "되돌리기 직전")
        default: String(localized: "직접 만든 것")
        }
    }
    var whenText: String { when.formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
    var detail: String { [whenText, game, wine].filter { !$0.isEmpty }.joined(separator: " · ") }
}

extension Runner {
    func loadSnapshots() {
        run(["snapshots"], quiet: true) { out, _ in
            self.snapshots = out.split(separator: "\n").compactMap { SnapshotItem(line: String($0)) }
        }
    }
    func makeSnapshot() {
        run(["snapshot", "make"]) { _, ok in
            self.loadSnapshots()
            if ok { self.showNotice(String(localized: "지금 Windows 환경과 설정을 스냅샷으로 남겼어요.")) }
        }
    }
    func deleteSnapshot(_ id: String) { run(["snapshot", "delete", id]) { _, _ in self.loadSnapshots() } }
    /// 되돌리기 전 상태도 스냅샷으로 남아서, 되돌린 게 마음에 안 들면 목록의 ‘되돌리기 직전’으로 다시 돌아올 수 있어요
    func restoreSnapshot(_ id: String) {
        warmBlocked = true
        run(["snapshot", "restore", id]) { _, ok in
            self.warmBlocked = false; self.warmTried = .distantPast
            self.loadSnapshots()
            if ok { self.showNotice(String(localized: "Windows 환경과 설정을 되돌렸어요. 게임 파일은 그대로예요. 되돌리기 전 상태도 스냅샷 목록에 남겨 뒀어요.")) }
        }
    }
    /// 게임이나 Wine이 업데이트되기 전 스냅샷 (status snapshot_before "<id> <때>")
    var snapshotBefore: (id: String, when: Date)? {
        let f = (status["snapshot_before"] ?? "").split(separator: " ").map(String.init)
        guard f.count == 2, let t = Double(f[1]) else { return nil }
        return (f[0], Date(timeIntervalSince1970: t))
    }
    func askRestoreSnapshot(_ id: String, _ when: Date) {
        let day = when.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        showNotice(String(localized: "\(day)에 떠 둔 Windows 환경과 설정으로 되돌릴까요? 게임 파일은 바꾸지 않아서 다시 받지 않아도 돼요. 지금 상태도 스냅샷으로 남겨요."),
                   actions: [(title: String(localized: "되돌리기"), run: { self.restoreSnapshot(id) })])
    }

    /// 다른 런처 창이나 터미널에서 데이터 폴더를 옮기는 중 (이 앱이 옮기는 중이면 busy가 막아요)
    var movingElsewhere: Bool { !busy && status["moving"] == "1" }
    /// 도중에 끄면 안 되는 일을 하는 중이면 그 까닭
    var quitWarning: String? {
        guard busy, !poweringOff else { return nil }
        switch lastCommand {
        case "move-home": return String(localized: "데이터 폴더를 옮기는 중이에요. 지금 끄면 옮기기를 그만두고 원래 자리에 그대로 둬요. 다음에 런처를 켜면 남은 것을 정리해요.")
        case "link-game": return String(localized: "게임을 가져오는 중이에요. 지금 끄면 다음에 처음부터 다시 가져와야 해요. 이미 있던 게임은 그대로 있어요.")
        case "snapshot": return String(localized: "스냅샷 작업이 아직 끝나지 않았어요. 지금 끄면 다음에 런처를 켤 때 마저 해요.")
        default: return nil
        }
    }
}

/// 설정: 스냅샷 목록과 만들기·되돌리기·지우기
struct SnapshotSection: View {
    @ObservedObject var r: Runner
    @State private var restore: SnapshotItem?

    var body: some View {
        Section {
            if r.snapshots.isEmpty { Text("아직 스냅샷이 없어요.").foregroundStyle(.secondary) }
            ForEach(r.snapshots) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: s.title)
                        Text(verbatim: s.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    Button("되돌리기…") { restore = s }.disabled(!s.usable)
                        .help(s.usable ? "" : "지금 깔린 Wine과 맞지 않아서 되돌릴 수 없어요")
                    Button("삭제", role: .destructive) { r.deleteSnapshot(s.id) }
                }
            }
            Button("지금 스냅샷 만들기") { r.makeSnapshot() }.disabled(!r.wineReady)
        } header: {
            Text("Windows 환경 스냅샷")
        } footer: {
            FoldNote(lines: ["게임 업데이트를 받기 전과 Wine을 바꾸기 전에 저절로 떠 둬요. 업데이트 뒤에 게임이 켜지지 않으면 그때로 되돌려 볼 수 있어요.",
                             "들어가는 것: 게임용 Windows 폴더, 레지스트리, 런처 설정, 게임 그래픽 설정. 게임 파일과 셰이더 캐시는 넣지 않고 되돌려도 그대로예요. 되돌린 뒤 게임이 로그인을 다시 하라고 할 수 있어요.",
                             "바뀐 부분만 자리를 써요. 저절로 뜬 것은 최근 것 몇 개만 남기고 지우고, 직접 만든 것은 지울 때까지 남아요."])
        }
        .disabled(r.maintenanceBlocked || r.gameRunning)
        .onAppear { r.loadSnapshots() }
        .alert("이 스냅샷으로 되돌릴까요?", isPresented: Binding(get: { restore != nil }, set: { if !$0 { restore = nil } }), presenting: restore) { s in
            Button("되돌리기") { r.restoreSnapshot(s.id) }
            Button("취소", role: .cancel) {}
        } message: { s in
            Text(verbatim: s.title + " · " + s.detail + "\n\n" + String(localized: "Windows 환경과 설정만 그때로 돌아가요. 게임 파일은 그대로 둬서 다시 받지 않아도 돼요. 지금 상태도 스냅샷으로 남겨요."))
        }
    }
}

// MARK: - 외장 SSD로 옮기기

/// silverctl move-check가 본 값
struct MoveCheck: Identifiable {
    let path: String
    let v: [String: String]
    var id: String { path }
    var state: String { v["move_state"] ?? "" }
    var volume: String { v["move_volume"] ?? (path as NSString).lastPathComponent }
    var fs: String { (v["move_fs"] ?? "").uppercased() }
    var hdd: Bool { v["move_ssd"] == "0" }
}

/// 고른 자리를 먼저 검사해서 보여 주고, 괜찮을 때만 ‘옮기기’가 눌려요. 포맷은 런처가 하지 않아요 (디스크 내용이 지워져서).
struct MoveSheet: View {
    @ObservedObject var r: Runner
    let check: MoveCheck
    @Environment(\.dismiss) var dismiss

    var problem: String? {
        switch check.state {
        case "ok", "same_disk": nil
        case "fs": String(localized: "이 디스크는 APFS가 아니라서 쓸 수 없어요. 디스크 유틸리티에서 APFS로 포맷하면 쓸 수 있지만, 포맷하면 디스크 안의 내용이 모두 지워져요. 필요한 파일은 먼저 옮겨 두세요.")
        case "space": String(localized: "자리가 모자라요. 원본의 1.1배가 비어 있어야 해요.")
        case "write": String(localized: "이 자리에 쓸 수 없어요. 다른 폴더를 골라 주세요.")
        case "inside": String(localized: "지금 데이터 폴더 안이에요. 다른 곳을 골라 주세요.")
        case "exists": String(localized: "이 자리에 이미 런처 데이터 폴더가 있어요. 다른 곳을 골라 주세요.")
        default: String(localized: "이 자리를 확인하지 못했어요. 다른 곳을 골라 주세요.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("데이터 폴더를 옮길까요?", systemImage: "externaldrive.fill").font(.system(size: 16, weight: .semibold))
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                row("옮길 곳", check.path)
                row("디스크", [check.volume, check.fs, check.v["move_bus"] ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                row("옮길 크기", Fmt.bytes(check.v["move_bytes"]))
                row("남은 공간", check.state == "same_disk" ? Fmt.bytes(check.v["move_free"])
                    : String(localized: "\(Fmt.bytes(check.v["move_free"])) (\(Fmt.bytes(check.v["move_need"])) 필요)"))
            }
            if let p = problem {
                Label { Text(verbatim: p).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.waiting) }
                    .font(.system(size: 12.5))
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    if check.state == "same_disk" {
                        Text("같은 디스크 안이라 복사하지 않고 바로 옮겨요.")
                    } else {
                        Text("1. 새 자리에 복사하고, 원본과 한 글자도 다르지 않은지 모두 대조해요.")
                        Text("2. 원래 자리는 링크로 바꾸고, 새 자리에서 Wine이 켜지는지 확인해요.")
                        Text("3. 확인이 끝난 뒤에만 원본을 지워요. 도중에 디스크가 빠지거나 맥이 꺼져도 원본은 남아 있어요.")
                        if check.hdd { Text("이 디스크는 SSD가 아니에요. 옮길 수는 있지만 게임을 불러오는 시간이 길어지고 끊길 수 있어요.").foregroundStyle(Ink.waiting) }
                        Text("게임이 커서 수십 분 걸릴 수 있어요. 그동안 맥이 잠들지 않게 해 두고, 게임할 때는 이 디스크를 늘 연결해 둬야 해요.").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if check.state == "fs" {
                    Button("디스크 유틸리티 열기") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app")) }
                }
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("옮기기") { dismiss(); r.moveHome(check.path) }.keyboardShortcut(.defaultAction).disabled(problem != nil || r.maintenanceBlocked)
            }
        }
        .padding(20).frame(width: 520)
    }

    func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(verbatim: value).lineLimit(1).truncationMode(.middle).help(value)
        }
        .font(.system(size: 12.5))
    }
}

// MARK: - DXMT로 그리는 중 배너

/// 게임이 D3DMetal이 아니라 DXMT로 그려질 때 첫 화면에 까닭과 할 일 하나를 보여 줘요 (status dxmt_why).
/// 닫으면 까닭이나 Wine 판이 바뀔 때까지 다시 띄우지 않아요.
struct DXMTBanner: View {
    @ObservedObject var r: Runner
    let openGraphics: () -> Void
    @AppStorage("dxmtBannerSeen") private var seen = ""
    @State private var license = false

    var why: String { r.status["dxmt_why"] ?? "" }
    var key: String { why + " " + (r.status["runtime"] ?? "") }
    var message: LocalizedStringKey {
        switch why {
        case "auto", "missing": "D3DMetal이 없어서 게임이 DXMT(DX11)로 그려져요. 나뭇잎과 머리카락에 검은 구멍이 보이고 더 느릴 수 있어요."
        case "arm64": "arm64 Wine이라 게임이 D3DMetal 대신 DXMT로 그려져요. 화면이 이상하면 설정 > 실험에서 끌 수 있어요."
        default: "게임이 DXMT(DX11)로 그려지고 있어요. 화면이 이상하면 D3DMetal로 바꿔 보세요."
        }
    }

    var body: some View {
        if !why.isEmpty && seen != key && !r.busy {
            HStack(spacing: 10) {
                Image(systemName: "paintbrush.pointed.fill").foregroundStyle(why == "auto" || why == "missing" ? Ink.waiting : Ink.silver)
                Text(message).font(.system(size: 12, weight: .medium)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                switch why {
                case "auto", "missing":
                    if r.d3dmetalDL { Button("D3DMetal 받기…") { license = true } } else { Button("그래픽 설정 열기", action: openGraphics) }
                case "chosen":
                    if r.gptkOK { Button("D3DMetal로 바꾸기") { r.binding("engine").wrappedValue = "d3dmetal" }.disabled(r.gameRunning) }
                    else { Button("그래픽 설정 열기", action: openGraphics) }
                default: EmptyView()
                }
                Button { seen = key } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("닫기")
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Ink.well.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16).padding(.bottom, 8)
            .sheet(isPresented: $license) { D3DMetalLicenseSheet(r: r, ver: r.d3dmetalDLVersions.first ?? "4") }
        }
    }
}
