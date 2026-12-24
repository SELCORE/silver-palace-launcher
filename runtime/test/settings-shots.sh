#!/bin/bash
# pictures of the settings tabs, the move sheet and the dxmt banner without opening the launcher (mac only).
# builds the app sources with a tiny main that draws them in an off-screen window. empty throwaway data folder.
#   runtime/test/settings-shots.sh <out folder> [language, default ko]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
OUT="${1:?out folder}"; LANGS="${2:-ko}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/sp-shots.XXXXXX")"; trap 'rm -rf "${W:?}"' EXIT
mkdir -p "$W/src" "$W/bin" "$W/home"
for f in app/*.swift; do sed 's/^@main$//' "$f" > "$W/src/$(basename "$f")"; done
cat > "$W/src/Shots.swift" <<'S'
import AppKit
import SwiftUI

struct ShotHost: View {
    @State var tab: Int
    @State var ask = false
    @State var motion = false
    var body: some View { SettingsPanel(r: Runner.shared, askExe: $ask, motionBackground: $motion, close: {}, tab: $tab) }
}

@main
struct Shots {
    @MainActor static func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    @MainActor static func show<V: View>(_ v: V, _ size: NSSize) -> (NSWindow, NSView) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let h = NSHostingView(rootView: v.preferredColorScheme(.dark))
        w.appearance = NSAppearance(named: .darkAqua); w.contentView = h; w.orderBack(nil)
        return (w, h)
    }
    @MainActor static func save(_ v: NSView, _ name: String) {
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/" + name + ".png"))
    }
    @MainActor static func scrollers(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrollers) }
    @MainActor static func main() {
        let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
        let r = Runner.shared, lang = CommandLine.arguments[2], now = Int(Date().timeIntervalSince1970)
        r.status = ["runtime": "wine-sp16", "prefix": "있음", "d3dmetal": "4.0b4", "d3dmetal_dl": "4,3", "runtime_flavor": "standard", "runtime_lite": "1", "runtime_arm64": "1",
                    "runtime_rollback": "wine-sp15", "home": "/tmp/x"]   // l10n: ignore
        r.settings = ["engine": "d3dmetal", "dx": "auto", "metalfx": "1", "shader_warm": "ask", "log_keep_days": "5", "log_max_gb": "2", "dl_limit": "0", "bg_fps": "auto", "pad_icons": "game"]
        for (n, tab) in [("0-general", 0), ("1-graphics", 1), ("2-game", 2), ("3-storage", 5), ("4-fix", 6), ("5-advanced", 3), ("6-experimental", 4)] {
            let (w, v) = show(ShotHost(tab: tab), NSSize(width: 780, height: 440))
            wait(1.5)
            r.snapshots = ["patch|\(now - 7200)|1.0.3|wine-sp16|1", "wine|\(now - 90000)|1.0.2|wine-sp15|1", "manual|\(now - 200000)|1.0.2|arm64-a6|0"]
                .enumerated().compactMap { SnapshotItem(line: "snapshot=s\($0.offset)|" + $0.element) }
            wait(0.3)
            let sv = scrollers(v).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
            let full = sv?.documentView?.frame.height ?? 0, page = max(sv?.contentView.bounds.height ?? 1, 1)
            for p in 0..<max(1, min(8, Int((full / page).rounded(.up)))) {
                if let sv, p > 0 { sv.contentView.scroll(to: NSPoint(x: 0, y: min(CGFloat(p) * page, full - page))); sv.reflectScrolledClipView(sv.contentView); wait(0.2) }
                save(v, "\(lang)-\(n)-\(p)")
            }
            w.orderOut(nil)
        }
        let gb = 1_000_000_000
        for (s, fs, ssd) in [("ok", "apfs", "1"), ("ok", "apfs", "0"), ("fs", "exfat", "1"), ("space", "apfs", "1")] {
            let c = MoveCheck(path: "/Volumes/Samsung T7 (게임)/Silver", v: ["move_state": s, "move_fs": fs, "move_ssd": ssd, "move_volume": "Samsung T7 (게임)", "move_bus": "USB",   // l10n: ignore
                              "move_bytes": "\(48 * gb)", "move_need": "\(53 * gb)", "move_free": "\((s == "space" ? 20 : 900) * gb)"])
            let v0 = NSHostingView(rootView: MoveSheet(r: r, check: c)), (w, v) = show(MoveSheet(r: r, check: c), v0.fittingSize)
            wait(0.4); save(v, "\(lang)-move-\(s)-ssd\(ssd)"); w.orderOut(nil)
        }
        for why in ["auto", "chosen", "arm64"] {
            r.status["dxmt_why"] = why
            let (w, v) = show(DXMTBanner(r: r, openGraphics: {}).frame(width: 1080).background(.gray), NSSize(width: 1080, height: 60))
            wait(0.4); save(v, "\(lang)-banner-\(why)"); w.orderOut(nil)
        }
        exit(0)
    }
}
S
swiftc -Onone -parse-as-library -target arm64-apple-macos14.0 -o "$W/bin/shots" "$W/src/"*.swift
cp -R app/Localization/*.lproj "$W/bin/"
for l in $LANGS; do SILVER_HOME="$W/home" "$W/bin/shots" "$OUT" "$l" -AppleLanguages "($l)"; done
ls "$OUT"
