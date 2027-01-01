// The pictures and the video behind the main window.
import SwiftUI
import AVFoundation
import CryptoKit

/// 공식 실행기(SilverPalaceLauncherGlobal)가 받아 두는 화면 묶음(template/manifest.json)을 읽어요. 평문 JSON이고,
/// 그림마다 CDN 주소, 실행기가 받아 둔 로컬 파일, md5가 적혀 있어요. 그림은 실행기가 받아 둔 것을 먼저 쓰고,
/// 없으면 CDN에서 받아 md5를 확인해요. 모두 ~/Library/Application Support/Silver Palace Launcher/cache/art/official에만 둬요
/// (저장소·릴리스에는 넣지 않아요). 아주르 런처가 넥슨 플러그 그림을 쓰던 방식과 같아요.
@MainActor
final class OfficialArt: ObservableObject {
    @Published var background: NSImage?
    @Published var lang = "en_US"

    var home: URL {
        AppChannel.home
    }
    var cache: URL { home.appendingPathComponent("cache/art/official") }

    /// The official manifest's language key for the launcher's current language (see Language.swift).
    static func preferredLang() -> String { AppLanguage.current.officialCode }

    /// 공식 실행기의 template 폴더 (Wine 사용자 이름은 crossover예요. 0.4.2의 arm64 Wine은 맥 계정 이름을 써서 다른 폴더가 남아 있을 수 있어요)
    func templateDir() -> URL? {
        let users = home.appendingPathComponent("prefix/drive_c/users")
        let fm = FileManager.default
        for u in ["crossover"] + ((try? fm.contentsOfDirectory(atPath: users.path)) ?? []) {
            let t = users.appendingPathComponent(u).appendingPathComponent("AppData/Roaming/SilverPalaceLauncherGlobal/template")
            if fm.fileExists(atPath: t.appendingPathComponent("manifest.json").path) { return t }
        }
        return nil
    }

    func load() async {
        lang = Self.preferredLang()
        let fm = FileManager.default
        try? fm.createDirectory(at: cache, withIntermediateDirectories: true)
        let saved = cache.appendingPathComponent("manifest.json")
        let tdir = templateDir()
        // 실행기가 더 새 묶음을 받아 두었으면 복사해 둬요 (실행기를 지워도 런처 그림은 남아요)
        if let t = tdir {
            let src = t.appendingPathComponent("manifest.json")
            let a = (try? fm.attributesOfItem(atPath: src.path)[.modificationDate] as? Date) ?? .distantPast
            let b = (try? fm.attributesOfItem(atPath: saved.path)[.modificationDate] as? Date) ?? .distantPast
            if a > b { try? fm.removeItem(at: saved); Missed.log("copy the official launcher's picture list") { try fm.copyItem(at: src, to: saved) } }
        }
        guard let data = try? Data(contentsOf: saved),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let modules = root["modules"] as? [String: Any] else { return }
        let now = Date().timeIntervalSince1970 * 1000

        // 지금 기간에 해당하는 항목의 이 언어 값 (없으면 영어)
        func current(_ key: String) -> [[String: Any]] {
            ((modules[key] as? [[String: Any]]) ?? []).compactMap { e in
                if let st = e["startTime"] as? Double, st > now { return nil }
                if let et = e["endTime"] as? Double, et < now { return nil }
                let langs = e["langs"] as? [String: Any] ?? [:]
                return (langs[lang] ?? langs["en_US"]) as? [String: Any]
            }
        }

        if let bg = current("mainThumbnail").first, let img = await image(bg, tdir) { background = img }
    }

    /// 그림 한 장: 캐시 → 실행기가 받아 둔 파일 → CDN 순서. md5가 맞는 것만 써요.
    private func image(_ e: [String: Any], _ tdir: URL?) async -> NSImage? {
        guard let md5 = (e["md5"] as? String)?.lowercased(), md5.count == 32 else { return nil }
        let ext = ((e["local"] as? String ?? e["cdn"] as? String ?? "") as NSString).pathExtension.lowercased()
        let file = cache.appendingPathComponent(md5 + "." + (ext.isEmpty ? "img" : ext))
        if let d = try? Data(contentsOf: file), Self.md5(d) == md5 { return NSImage(data: d) }
        var data: Data?
        if let t = tdir, let local = e["local"] as? String, let d = try? Data(contentsOf: t.appendingPathComponent(local)),
           Self.md5(d) == md5 { data = d }
        if data == nil, let s = e["cdn"] as? String,
           let u = URL(string: s) ?? s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:)),
           let (d, r) = try? await URLSession.shared.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200,
           Self.md5(d) == md5 { data = d }
        guard let d = data else { return nil }
        Missed.log("keep a picture") { try d.write(to: file, options: .atomic) }
        return NSImage(data: d)
    }
    static func md5(_ d: Data) -> String { Insecure.MD5.hash(data: d).map { String(format: "%02x", $0) }.joined() }
}

/// 공식 사이트(silverpalace.elementagames.com) 첫 화면 영상. 앱이 처음 켤 때 공식 사이트에서 받아
/// ~/Library/Application Support/Silver Palace Launcher/cache/art/site 에만 둬요 (저장소·릴리스에는 없어요).
/// 일주일에 한 번 사이트 영상이 바뀌었는지(Last-Modified) 보고, 바뀌었으면 새로 받아요.
@MainActor
final class SiteArt: ObservableObject {
    static let videoURL = URL(string: "https://silverpalace.elementagames.com/media/home_kv.mp4")!
    @Published var video: URL?
    @Published var generation = 0      // 파일을 바꿨을 때 플레이어를 새로 만들게 해요

    var dir: URL {
        AppChannel.home.appendingPathComponent("cache/art/site")
    }

    func load() async {
        let fm = FileManager.default
        let v = dir.appendingPathComponent("hero.mp4"), stamp = dir.appendingPathComponent("hero.stamp")
        let had = fm.fileExists(atPath: v.path)
        if had { video = v }
        let d = UserDefaults.standard, now = Date().timeIntervalSince1970
        if had && now - d.double(forKey: "siteVideoChecked") < 7 * 86400 { return }
        var req = URLRequest(url: Self.videoURL, timeoutInterval: 120)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        if had, let old = try? String(contentsOf: stamp, encoding: .utf8), !old.isEmpty {
            req.setValue(old, forHTTPHeaderField: "If-Modified-Since")
        }
        guard let (tmp, resp) = try? await URLSession.shared.download(for: req),
              let http = resp as? HTTPURLResponse else { return }
        d.set(now, forKey: "siteVideoChecked")
        guard http.statusCode == 200, (http.mimeType ?? "").hasPrefix("video/") else { return }   // 304면 그대로
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        video = nil
        try? fm.removeItem(at: v)
        guard (try? fm.moveItem(at: tmp, to: v)) != nil else { return }
        try? (http.value(forHTTPHeaderField: "Last-Modified") ?? "").write(to: stamp, atomically: true, encoding: .utf8)
        generation += 1
        video = v
    }
}

/// 소리 없이 반복 재생해요. 게임 중이거나 창이 가려져 있으면 멈춰서 CPU·GPU를 쓰지 않아요.
struct LoopingVideo: NSViewRepresentable {
    let url: URL
    let playing: Bool

    final class PlayerView: NSView {
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
        var url: URL?
        var wantPlay = false
        private var obs: NSObjectProtocol?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            let l = AVPlayerLayer(player: player)
            l.videoGravity = .resizeAspectFill
            layer = l
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
        }
        required init?(coder: NSCoder) { fatalError() }

        func load(_ u: URL) {
            guard u != url else { return }
            url = u
            player.removeAllItems()
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: u))
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let o = obs { NotificationCenter.default.removeObserver(o); obs = nil }
            guard let w = window else { player.pause(); return }
            obs = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                         object: w, queue: .main) { [weak self] _ in self?.apply() }
            apply()
        }
        func apply() {
            let visible = window?.occlusionState.contains(.visible) ?? false
            if wantPlay && visible { player.play() } else { player.pause() }
        }
        deinit { if let o = obs { NotificationCenter.default.removeObserver(o) } }
    }

    func makeNSView(context: Context) -> PlayerView { PlayerView(frame: .zero) }
    func updateNSView(_ v: PlayerView, context: Context) {
        v.load(url)
        v.wantPlay = playing
        v.apply()
    }
    static func dismantleNSView(_ v: PlayerView, coordinator: ()) { v.player.pause() }
}
