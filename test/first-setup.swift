import AppKit
import GameController
import SwiftUI

/// The first screen of the app, with the real app code and a fake silverctl.sh (test/first-setup.sh): draws it into a picture, and
/// presses its button. Then the windows that Game Start and a crash can show: once, not every time.
///   FirstSetup shot <file.png>      FirstSetup flow
/// And the bar at the bottom while the game downloads: what it says, and a picture of every state.
///   FirstSetup download             FirstSetup bar <start of the file names>
/// And the one update button: what it runs, then the app that opens after the launcher was replaced, and its card in a picture.
///   FirstSetup update             FirstSetup update-rest             FirstSetup update-card <start of the file names>
/// And the log window: what its copy button copies, and a picture of it.
///   FirstSetup log <start of the file names>
/// And every tab of Settings in one tall picture each, with how far it scrolls.
///   FirstSetup settings <start of the file names>
/// And the controller check with made up controllers: finds, reads and loses them, and a picture of it.
///   FirstSetup pads <start of the file names>
@main struct FirstSetupTest {
    @MainActor static var failed = 0
    @MainActor static func ok(_ name: String, _ good: Bool, _ got: String = "") { print(good ? "  ok   \(name)" : "  FAIL \(name) \(got)"); if !good { failed += 1 } }
    @MainActor static func wait(_ s: Double, _ until: () -> Bool = { false }) {
        let end = Date().addingTimeInterval(s)
        while Date() < end && !until() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }
    static let id = Bundle.main.bundleIdentifier!, home = ProcessInfo.processInfo.environment["SILVER_HOME"]!
    static let d = UserDefaults.standard
    static func put(_ name: String, _ text: String) { try! text.write(toFile: home + "/" + name, atomically: true, encoding: .utf8) }
    /// what silverctl was asked to do, without looking at things
    static func did() -> [String] {
        ((try? String(contentsOfFile: home + "/did", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
            .filter { $0.hasPrefix("install-all") || $0.hasPrefix("mac-check --apply") || $0.hasPrefix("setup") || $0 == "play" || $0 == "shader-warm --skip" }
    }
    static let none = "d3dmetal_dl=4,3\nplaytime_sessions=0\n"
    static let wine = "runtime=silver-wine\nprefix=있음\nd3dmetal=4.0\n"

    /// a mac as it is when the app opens the first time, plus what the test wants different
    @MainActor static func fresh(_ status: String = none, settings: String = "engine=d3dmetal\n") {
        d.removePersistentDomain(forName: id)
        put("status", status); put("settings", settings); put("did", ""); try? FileManager.default.removeItem(atPath: home + "/fail")
        var back = false
        Runner.shared.refresh { back = true }
        wait(10) { back }; wait(0.3)
    }
    @MainActor static func window() -> NSWindow {
        let size = NSSize(width: ContentView.width, height: ContentView.heroHeight + ContentView.barHeight)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: Backdrop().frame(width: size.width, height: size.height).firstRunSetup(Runner.shared))
        w.contentView!.layoutSubtreeIfNeeded(); wait(1)
        return w
    }
    @MainActor static func press(_ w: NSWindow) {   // the button is the default one: Return presses it
        let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                 context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        _ = w.performKeyEquivalent(with: e)
    }

    static let gb: Int64 = 1 << 30
    /// the bar as it is when the official launcher has downloaded this much, at this speed for the last minute (nil: nothing came)
    @MainActor static func downloading(_ state: String = "downloading", tenths: Int64 = 10, from: String = "1.0.0.0", target: String = "", game: String = "", speed: Int64? = 8) {
        put("status", none + wine + "game=\(game)\nlauncher=/x/Launcher.exe\nlauncher_running=1\n")
        let bytes = tenths * gb / 10, r = Runner.shared
        put("download-status", "state=\(state)\ndl_hours=2-7\nbytes=\(bytes)\ngb=\(tenths / 10).\(tenths % 10)\nparts=0\nlauncher=running\nwindow=hidden\nfrom=\(target.isEmpty ? "" : from)\ntarget=\(target)\n")
        var back = false
        r.refresh { back = true }; wait(10) { back }
        r.dlSpeed = DownloadSpeed()
        for s in stride(from: Int64(57), through: 3, by: -3) { r.dlSpeed.saw(bytes - s * (speed ?? 0) << 20, at: Date().addingTimeInterval(TimeInterval(-s))) }
        r.poll(); wait(5) { r.dlState == state && r.dl["bytes"] == String(bytes) && r.dlTarget == target }; wait(0.3)
    }
    @MainActor static func bar() -> ContentView { ContentView(r: Runner.shared) }

    /// The next state silverctl reports. Returns the window it brought up (nil: none), and closes it with Close.
    @MainActor static func next(_ status: String) -> String? {
        put("status", status); var back = false
        Runner.shared.refresh { back = true }
        wait(10) { back }; wait(0.3)
        return close()
    }
    @MainActor static func close() -> String? { let r = Runner.shared, n = r.notice; r.notice = nil; r.noticeActions = []; return n }
    /// Presses Game Start: the window that came instead (nil: none), and whether the game was started.
    @MainActor static func pressPlay() -> (window: String?, started: Bool) {
        put("did", ""); Runner.shared.play(); wait(1.5) { did().contains("play") }; wait(0.3) { !Runner.shared.busy }
        return (close(), did().contains("play"))
    }
    @MainActor static func notices(_ r: Runner, first: Int) {
        let now = Int(Date().timeIntervalSince1970), base = none + wine
        fresh(base); _ = close()
        var p = pressPlay()
        ok("first game start: a window only if this mac needs one", (p.window != nil) == (first > 0) && p.started == (first == 0), "\(p)")
        p = pressPlay(); ok("closed it without 'start anyway': the next press starts the game", p.window == nil && p.started, "\(p)")

        func app(_ name: String) -> HeavyApps.Use { .init(id: name, name: name, bytes: ProcessInfo.processInfo.physicalMemory) }
        r.otherApps = { [app("Hog")] }
        p = pressPlay(); ok("another app fills the memory: named, not started yet", p.window?.contains("Hog (") == true && !p.started, "\(p)")
        let was = r.log.count
        p = pressPlay(); ok("the next press starts the game, only a line in the log", p.window == nil && p.started && r.log.suffix(r.log.count - was).contains("Hog ("), "\(p)")
        r.otherApps = { [app("Hog2")] }; p = pressPlay(); ok("another one right after: no second window today", p.window == nil && p.started, "\(p)")
        d.set(1.0, forKey: "heavyAppsShown"); r.otherApps = { [app("Hog3")] }; r.play(); ok("days later: told about the new one", r.notice?.contains("Hog3") == true)
        r.noticeActions.first { $0.title == String(localized: "다시 알리지 않기") }?.run(); _ = close(); d.set(1.0, forKey: "heavyAppsShown")
        r.otherApps = { [app("Hog4")] }; p = pressPlay(); ok("don't tell me again: never again", p.window == nil && p.started, "\(p)")
        r.otherApps = { [] }

        let playing = base + "game_running=1\nplay_open=\(now - 600)\n"
        fresh(base); d.set(false, forKey: GameAlerts.enabledKey); ok("the game got very big: told while it runs", next(playing + "mem_big=\(now - 20) 18000\n") != nil)
        ok("not twice", next(playing + "mem_big=\(now - 20) 18000\n") == nil)
        fresh(base); ok("the game is over already: nothing", next(base + "mem_big=\(now - 20) 18000\n") == nil)
        fresh(base); d.set(false, forKey: GameAlerts.enabledKey)
        put("status", playing + "mem_big=\(now - 10) 18000\n"); var back = false; r.refresh { back = true }; wait(10) { back }; wait(0.3)
        let hint = r.notice != nil; put("status", base); back = false; r.refresh { back = true }; wait(10) { back }; wait(0.3)
        ok("the window goes away with the game", hint && r.notice == nil, "\(hint), \(r.notice ?? "none")"); _ = close()

        ok("crash of unknown cause: told", next(base + "crash_cause=\(now - 90) game\n") != nil)
        let lines = r.log.count
        ok("the next crash: only a line in the log", next(base + "crash_cause=\(now - 60) wine\n") == nil && r.log.count > lines)
        ok("same with another Wine: told once more", next(base.replacingOccurrences(of: "silver-wine", with: "silver-wine-2") + "crash_cause=\(now - 30) game\n") != nil)

        fresh(base); ok("ray tracing crash: told", next(base + "crash_cause=\(now - 90) rt\n") != nil)
        ok("again: not", next(base + "crash_cause=\(now - 80) rt\n") == nil)
        r.crashFix("rt"); wait(5) { r.notice != nil }; _ = close()
        ok("turned off, on again later, crashes: told", next(base + "crash_cause=\(now - 70) rt\n") != nil)

        fresh(base); ok("two things at once: one window", next(base + "crash_cause=\(now - 90) rt\nmem_quit=\(now - 90) 20000\n") != nil && r.notice == nil)
        wait(3) { r.notice != nil }; ok("the other one after it, not lost", close() != nil); wait(1); ok("and that was all", close() == nil)

        fresh(base); ok("gpu hang: told", next(base + "gpu_crash=\(now - 90) 0 0\n") != nil)
        ok("the next one: not", next(base + "gpu_crash=\(now - 60) 0 0\n") == nil)
        ok("game closed before it filled the memory: told", next(base + "mem_quit=\(now - 90) 20000\n") != nil)
        ok("every time, it didn't start", next(base + "mem_quit=\(now - 60) 20000\n") != nil)

        func quiet(_ settings: String = "engine=d3dmetal\n") { fresh(base, settings: settings); MacNotice.markSeen(); d.set(true, forKey: "safariAck") }
        quiet(); _ = next(base + "bad_ends=\(now - 90):game:0,\(now - 80):game:0\n")
        p = pressPlay(); ok("two bad ends: safe mode offered", p.window != nil && !p.started, "\(p)")
        p = pressPlay(); ok("closed: not again", p.window == nil && p.started, "\(p)")
        _ = next(base + "bad_ends=\(now + 10):game:0,\(now + 20):game:0\n")
        p = pressPlay(); ok("two more bad ends: still not", p.window == nil && p.started, "\(p)")

        quiet("engine=d3dmetal\nmetalfx=1\n"); let hangs = "gpu_hangs=\(now - 90):1:0,\(now - 80):1:0\nbad_ends=\(now - 90):gpu:0,\(now - 80):gpu:0\n"
        _ = next(base + hangs); p = pressPlay(); ok("two gpu hangs: one offer", p.window != nil && !p.started, "\(p)")
        p = pressPlay(); ok("closed: no second window after it", p.window == nil && p.started, "\(p)")

        fresh(base + "runtime_latest=silver-wine-9\n"); put("fail", "")
        var tried = false; r.updateRuntime(auto: true) { _ in tried = true }; wait(5) { tried }
        ok("new Wine didn't come in by itself: told", close() != nil)
        tried = false; r.updateRuntime(auto: true) { _ in tried = true }; wait(5) { tried }
        ok("tried again at the next start: not told again", close() == nil && r.lastError == nil)
        put("status", base); try? FileManager.default.removeItem(atPath: home + "/fail"); tried = false; r.updateRuntime(auto: true) { _ in tried = true }; wait(5) { tried }
        ok("came in by itself: no window", close() == nil)
    }

    static let playable = none + wine + "game=/x/SilverPalaceClient.exe\nlauncher=/x/Launcher.exe\nruntime_latest=silver-wine-sp99\n"
    /// what silverctl was asked to change, in order
    static func changed() -> [String] {
        ((try? String(contentsOfFile: home + "/did", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init).compactMap { l in
            let w = l.split(separator: " ").map(String.init)
            guard ["check-update", "self-update", "install-runtime", "game-update", "download-resume", "play", "launcher-warm"].contains(w[0]) else { return nil }
            return ([w[0]] + w.dropFirst().filter { $0.hasPrefix("--stop") || $0 == "--check" }).joined(separator: " ")
        }
    }
    @MainActor static func download(_ state: String, launcher: String = "running") {
        put("download-status", "state=\(state)\nbytes=1\ngb=0.0\nlauncher=\(launcher)\nwindow=hidden\n"); let r = Runner.shared
        r.poll(); wait(5) { r.dlState == state && r.dl["launcher"] == launcher }; wait(0.4)
    }
    /// a mac where everything was there already, and what the update check will say
    @MainActor static func before(_ check: String, status: String = "", state: String = "done") {
        for f in ["fail-launcher", "result", "check-update"] { try? FileManager.default.removeItem(atPath: home + "/" + f) }
        let r = Runner.shared
        if check != "unknown" { put("check-update", "current=0\nupdate=\(check)\n") }
        r.updateAll = nil; r.newVersion = nil; r.lastError = nil; r.runtimeUpdateTried = true   // else Wine goes in by itself before the press
        fresh(playable + status, settings: "engine=d3dmetal\nlauncher_warm=0\n"); _ = close(); download(state, launcher: "off"); put("did", "")
    }
    @MainActor static func card() -> String { let r = Runner.shared; return UpdateAll.Part.allCases.map { "\(r.updateAll?[$0] ?? .waiting)" }.joined(separator: " | ") + " did \(changed())" }
    /// the minute without a download is over
    @MainActor static func minuteOver() {
        let r = Runner.shared; wait(8) { r.gameUpdateWatch != nil && !r.busy }
        download("done")   // first, or a look that still says the launcher is off ends the watch below at once
        var g = GameUpdateWatch(now: Date().addingTimeInterval(-70)); _ = g.saw(state: "done", launcherUp: true, now: Date().addingTimeInterval(-70)); r.gameUpdateWatch = g
        download("done")
    }
    @MainActor static func update(_ r: Runner) {
        before("none"); r.updateEverything(); r.updateEverything(); minuteOver()
        ok("nothing new: all three were looked at, once", changed() == ["check-update", "game-update --check"] && r.updateAll?.active == false && r.updateAll?.failed == false && r.updateAll?.changed == false, card())

        before("none", status: "runtime_update=1\n"); r.updateEverything(); wait(8) { r.updateAll?.game == .working && !r.busy }
        ok("a new Wine: first Wine, then the game", changed() == ["check-update", "install-runtime --stop-wine", "game-update --check"] && r.updateAll?.wine == .updated("sp99"), card())
        ok("no window about it", close() == nil); download("downloading")
        ok("the patch comes: the card says so", r.updateAll?.game == .downloading && r.updateAll?.active == false, card()); download("done")
        ok("and when it's all there", r.updateAll?.game == .updated(""), card())

        before("none", status: "runtime_update=1\n"); put("fail", ""); r.updateEverything(); minuteOver()
        ok("Wine fails: its line says why, the game still had its turn", r.updateAll?.wine == .failed("no network") && r.updateAll?.game == .newest, card())
        ok("no second message for the same thing", close() == nil && r.lastError == nil)

        before("unknown", status: "runtime_update=1\n"); r.updateEverything(); minuteOver()
        ok("github doesn't answer: Wine and the game go on", r.updateAll?.failed == true && r.updateAll?.wine == .updated("sp99") && r.updateAll?.game == .newest, card())

        before("1"); put("fail-launcher", ""); r.updateEverything(); minuteOver()
        ok("the new launcher is broken: the same", r.updateAll?.launcher == .failed("bad signature") && r.updateAll?.game == .newest && r.lastError == nil, card())

        before("1"); d.set("1", forKey: "skippedUpdate"); r.updateEverything(); minuteOver()
        ok("a launcher the player went back from stays out", !changed().contains("self-update --stop-wine") && r.updateAll?.failed == false, card())

        before("none", state: "paused"); r.updateEverything(); wait(8) { r.updateAll?.active == false }
        ok("a patch that was cut off goes on", changed() == ["check-update", "download-resume"] && r.updateAll?.game == .downloading, card())

        before("none", status: "game_running=1\nrunning=1\nruntime_update=1\n"); r.updateEverything(); wait(8) { r.notice != nil }
        let go = r.noticeActions.first; ok("a game is running: asks first", close() != nil && changed() == ["check-update"] && r.updateAll == nil, card())
        go?.run(); wait(8) { r.updateAll?.active == false }
        ok("allowed: closes it for the update", changed().contains("install-runtime --stop-game"), card())
        before("none", status: "game_running=1\nrunning=1\n"); r.updateEverything(); wait(8) { r.updateAll?.active == false }
        ok("nothing to put in: the game isn't touched", close() == nil && changed() == ["check-update"], card())

        before("none"); r.updateEverything(); wait(8) { r.updateAll?.game == .working && !r.busy }; MacNotice.markSeen(); d.set(true, forKey: "safariAck")
        ok("Game Start is free while it looks for a patch", r.canPlay); r.play(); wait(5) { changed().contains("play") }
        ok("and ends the looking", changed().last == "play" && r.updateAll?.active == false, card()); wait(5) { !r.busy }; r.cancelPlayRetry(); _ = close()

        before("1", status: "runtime_update=1\n"); d.set(true, forKey: "autoPlay")
        if failed > 0 { exit(1) }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in put("quit", "") }
        // with a sheet open, as when the update is pressed next to the controller check
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; sheet.isReleasedWhenClosed = false; w.orderFrontRegardless(); w.beginSheet(sheet); wait(1)
        print("  a sheet is open: \(w.attachedSheet != nil), holds a quit back: \(sheet.preventsApplicationTerminationWhenModal)")
        r.updateEverything(); wait(10); print("  FAIL still here: \(card())"); exit(1)
    }
    /// The app that opens after the swap: same settings, next version.
    @MainActor static func updateRest(_ r: Runner) {
        ok("before the restart: only the launcher", changed() == ["check-update", "self-update --stop-wine"], "\(changed())")
        put("did", ""); r.start(); wait(10) { r.updateAll?.game == .working && !r.busy }
        ok("goes on with Wine and the game by itself", changed() == ["install-runtime --stop-wine", "game-update --check"] && r.updateAll?.launcher == .updated("1") && r.updateAll?.wine == .updated("sp99"), card())
        ok("no window, and the game doesn't start although it starts with the launcher", close() == nil && !changed().contains("play"))
        minuteOver(); ok("done, and nothing is left for the next start", r.updateAll?.active == false && UpdateAll.saved() == nil && d.object(forKey: UpdateAll.key) == nil, card())
    }

    final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true }; override var isKeyWindow: Bool { true } }
    final class Hits { var n = 0 }
    /// Opens and closes a folded group the way a person does. A plain button of the same style goes first: only a way of
    /// clicking that works on it says anything about the folded line.
    @MainActor static func clicks() {
        func scrolls(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
        func high(_ w: NSWindow) -> Int { Int(scrolls(w.contentView!).compactMap { $0.documentView?.frame.height }.max() ?? 0) }
        func open<V: View>(_ rows: V) -> NSWindow {
            let v = NSHostingView(rootView: Form { Section { rows } }.formStyle(.grouped)); v.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
            let w = KeyWindow(contentRect: NSRect(x: -20000, y: -20000, width: 600, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false; w.contentView = v; w.orderFrontRegardless(); v.layoutSubtreeIfNeeded(); wait(0.6)
            return w
        }
        func mouse(_ w: NSWindow, _ y: CGFloat) {
            func e(_ t: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with: t, location: NSPoint(x: 300, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(e(.leftMouseUp), atStart: false)   // a view that tracks the mouse itself waits for this one
            w.sendEvent(e(.leftMouseDown)); w.sendEvent(e(.leftMouseUp)); wait(0.5)
            while NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .default, dequeue: true) != nil {}
        }
        /// what VoiceOver does
        func press(_ w: NSWindow) {
            func find(_ x: Any, _ deep: Int) -> NSAccessibilityProtocol? {
                guard deep < 30, let x = x as? NSAccessibilityProtocol else { return nil }
                if x.accessibilityRole() == .button { return x }
                for c in x.accessibilityChildren() ?? [] { if let b = find(c, deep + 1) { return b } }
                return nil
            }
            _ = find(w.contentView!, 0)?.accessibilityPerformPress(); wait(0.5)
        }
        let hits = Hits(), control = open(Button { hits.n += 1 } label: { HStack { Text(verbatim: "x"); Spacer() }.contentShape(Rectangle()) }.buttonStyle(.plain))
        var ways: [(String, (NSWindow) -> Void)] = []
        if let y = stride(from: CGFloat(16), through: 72, by: 8).first(where: { mouse(control, $0); return hits.n > 0 }) { ways.append(("a click", { mouse($0, y) })) }
        hits.n = 0; press(control); if hits.n > 0 { ways.append(("VoiceOver's press", press)) }
        control.close()
        ok("a plain button can be clicked in this test", !ways.isEmpty)
        for (name, go) in ways {   // it opens and folds with an animation: on a busy mac it takes more than the half second after a click
            let w = open(FoldRows("녹화") { ForEach(0..<5, id: \.self) { Text(verbatim: "\($0)") } }), shut = high(w)
            go(w); wait(5) { high(w) > shut + 100 }; let far = high(w); ok("\(name) on a folded line opens it", far > shut + 100, "\(shut) high, then \(far)")
            go(w); wait(5) { high(w) == shut }; ok("\(name) again folds it", high(w) == shut, "\(high(w)) instead of \(shut)")
            w.close()
        }
    }

    /// Settings > Game > Controller > Check Controller, with controllers that only exist in here (GCController's own snapshots).
    @MainActor static func pads(_ to: String) {
        let lang = AppLanguage.current.rawValue
        fresh()
        var there: [GCController] = [], metal: [PadHardware] = []
        let c = PadCheck(controllers: { there }, hardware: { metal })
        func part(_ id: String) -> PadCheck.Button? { c.pads.first?.buttons.first { $0.id == id } }
        func picture(_ name: String) {
            let v = NSHostingView(rootView: PadCheckSheet(r: Runner.shared, check: c)); v.frame = NSRect(x: 0, y: 0, width: 560, height: 420)
            let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded(); wait(0.4)
            let pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: pic); w.contentView = nil; w.close(); wait(0.2)
            try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: to + "-" + name + ".png"))
        }
        c.start(); ok("\(lang) pads: looks first, doesn't say there is none", c.looking && c.pads.isEmpty)
        wait(5) { !c.looking }; ok("\(lang) pads: then says there is none", !c.looking && c.pads.isEmpty && c.unread.isEmpty)
        picture("none"); c.start()

        let pad = GCController.withExtendedGamepad(), g = pad.extendedGamepad!
        there = [pad]; metal = [PadHardware(name: "Fake", vendor: 0x045e, link: .bluetooth, place: "a")]
        wait(3) { !c.pads.isEmpty }
        let got = c.pads.first
        ok("\(lang) pads: shows up by itself, on bluetooth", got?.link == .bluetooth && c.unread.isEmpty, "\(String(describing: got?.link))")
        let ids = got?.buttons.map(\.id) ?? []
        ok("\(lang) pads: every button once, no stick directions", Set(ids).count == ids.count && ids.contains(GCInputButtonA) && ids.suffix(4) == ["up", "down", "left", "right"] && !ids.contains { $0.contains("Thumbstick ") && !$0.contains("Button") } && got?.sticks.count == 2, "\(ids)")
        g.buttonA.setValue(1); wait(1) { part(GCInputButtonA)?.pressed == true }
        ok("\(lang) pads: a press lights up that button and no other", c.pads.first?.buttons.filter(\.pressed).map(\.id) == [GCInputButtonA], "\(c.pads.first?.buttons.filter(\.pressed).map(\.id) ?? [])")
        g.buttonA.setValue(0); wait(1) { part(GCInputButtonA)?.pressed == false }
        ok("\(lang) pads: let go: off, but marked as tried", part(GCInputButtonA)?.pressed == false && part(GCInputButtonA)?.tried == true && part(GCInputButtonB)?.tried == false)
        g.dpad.setValueForXAxis(0, yAxis: 1); g.leftThumbstick.setValueForXAxis(-1, yAxis: 0.2); g.rightTrigger.setValue(0.4)
        wait(1) { c.pads.first?.sticks.first?.x == -1 }
        ok("\(lang) pads: d-pad up, stick left, trigger", part("up")?.pressed == true && part("down")?.pressed == false && c.pads.first?.sticks.first?.tried == true
            && c.pads.first?.sticks.last?.tried == false && (part(GCInputRightTrigger)?.value ?? 0) > 0.3, "\(String(describing: c.pads.first))")
        picture("one")   // the window closing stops it
        ok("\(lang) pads: closing the window lets go of everything", c.pads.isEmpty && pad.physicalInputProfile.valueDidChangeHandler == nil)
        g.dpad.setValueForXAxis(0, yAxis: 0); g.leftThumbstick.setValueForXAxis(0, yAxis: 0)

        c.start(); there = []; metal = [PadHardware(name: "Old Joystick", vendor: 0x1234, link: .usb, place: "b")]
        wait(1.5); ok("\(lang) pads: only hardware so far: waits before it calls it unreadable", c.unread.isEmpty)
        wait(6) { !c.unread.isEmpty }; ok("\(lang) pads: then says macOS can't read it", c.unread.map(\.name) == ["Old Joystick"] && c.pads.isEmpty && !c.looking)
        picture("unread"); c.start()
        if lang == "en" {
            for n in 0..<20 { there = n % 2 == 0 ? [pad, GCController.withExtendedGamepad()] : []; c.look(); c.draw() }
            ok("pads: 20 times on and off", c.pads.isEmpty)
            there = (0..<6).map { _ in GCController.withExtendedGamepad() }; c.look(); ok("pads: six at once", c.pads.count == 6)
            let p = Date(); for _ in 0..<100 { c.draw() }; print("  one picture with six controllers: \(String(format: "%.2f", -p.timeIntervalSinceNow * 10)) ms")
            let h = Date(); let real = PadHardware.connected(); print("  the real list of hardware: \(real.count) in \(String(format: "%.1f", -h.timeIntervalSinceNow * 1000)) ms")
            let live = PadCheck(); live.start(); wait(3); ok("pads: the real thing on this mac runs", !live.looking || !real.isEmpty); live.stop()
            weak var gone: PadCheck?; do { let x = PadCheck(controllers: { [pad] }, hardware: { [] }); x.start(); gone = x }
            ok("pads: nothing keeps it alive", gone == nil)
        }
        c.stop()
    }

    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        defer { d.removePersistentDomain(forName: id) }
        let r = Runner.shared, args = CommandLine.arguments
        r.otherApps = { [] }   // what runs on this mac is not part of the test
        if args[1] == "shot" {
            fresh(); r.macCheck(); wait(5) { !r.macSpec.isEmpty }
            let room = ContentView.heroHeight + ContentView.barHeight - 24
            let card = NSHostingView(rootView: SetupModePicker(r: r) {}.choicePage.frame(width: SetupModePicker.cardWidth)).fittingSize
            let custom = NSHostingView(rootView: SetupModePicker(r: r) {}.customPage.frame(width: SetupModePicker.cardWidth)).fittingSize
            ok("\(AppLanguage.current.rawValue): card \(Int(card.height)) and custom page \(Int(custom.height)) high, room for \(Int(room))", card.height <= room && custom.height <= room)
            let v = window().contentView!, pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: pic)
            try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
            d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        if args[1] == "download" {
            fresh()
            func says(_ name: String, _ title: String, _ detail: String, _ button: String) {
                let got = [r.downloadTitle, r.downloadDetail, bar().primaryTitle]
                ok(name, got == [title, detail, button] && bar().subtitle != detail, "\(got) and below the title '\(bar().subtitle)'")
            }
            downloading()
            says("first download", "Downloading the game", "1.0 of about 42 GB · 8.0 MB/s · about 1h 30m left", "Downloading 2%")
            downloading(speed: nil)
            says("nothing comes in for a while: says so, no 0 MB/s", "Downloading the game", "1.0 of about 42 GB · nothing coming in right now, waiting", "Downloading 2%")
            downloading(tenths: 431)
            says("more than the size we know", "Downloading the game", "43.1 GB downloaded · 8.0 MB/s", "Downloading…")
            downloading(target: "1.0.1.0")
            says("a version folder but no game yet: not called a new version", "Downloading the game", "1.0 GB downloaded · 8.0 MB/s", "Downloading…")
            downloading(target: "1.0.1.0", game: "/x/SilverPalaceClient.exe", speed: 25)
            says("an update", "Downloading version 1.0.1.0", "1.0 GB downloaded · 25 MB/s", "Downloading…")
            func logged(_ name: String, _ want: String) { let last = r.log.split(separator: "\n").last.map(String.init) ?? ""; ok(name, last.contains(want), last) }
            func again() { downloading("paused"); r.log = "" }   // a line comes at once only when the state changes
            again(); downloading(target: "1.0.1.0", game: "/x/SilverPalaceClient.exe", speed: 25)
            logged("log: from which version to which", "Downloading version 1.0.1.0 · 1.0.0.0 → 1.0.1.0 · 1.0 GB downloaded")
            again(); downloading(target: "1.0.1.0"); logged("log: also while there is no game yet", "Downloading the game · 1.0.0.0 → 1.0.1.0 · ")
            again(); downloading(from: "1.0.1.0", target: "1.0.1.0", game: "/x/a.exe"); logged("log: the same version again", " · 1.0.1.0 → 1.0.1.0 · ")
            again(); downloading(); logged("log: no version folder, no arrow", "Downloading the game · 1.0 of about 42 GB"); ok("log: really none", !r.log.contains("→"), r.log)
            downloading("installing", tenths: 300)
            says("unpacking", "Unpacking game files", "Unpacking into the game folder · 30.0 GB left", "Installing…")
            print(failed == 0 ? "all good" : "\(failed) failed")
            d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        if args[1] == "update" { update(r) }
        if args[1] == "update-rest" { updateRest(r); d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1) }
        if args[1] == "update-card" {
            fresh(playable); let lang = AppLanguage.current.rawValue
            var going = UpdateAll(); going[.launcher] = .updated("0.5.4"); going[.wine] = .working
            var over = UpdateAll(); over[.launcher] = .failed(String(localized: "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요."))
            over[.wine] = .skipped(String(localized: "Wine을 되돌려 둔 상태예요. 이 런처 판의 새 Wine으로 알아서 바꾸지 않아요."))
            over[.game] = .failed(L10n.lookup("인터넷에 닿지 않아서 게임 업데이트를 확인하지 못했어요. 인터넷 연결을 확인해 주세요."))
            for (name, u) in [("going", going), ("over", over)] {
                r.updateAll = u
                let high = NSHostingView(rootView: UpdateAllCard(r: r)).fittingSize.height
                ok("\(lang): the update card, \(name): \(Int(high)) high", high > 60 && high < 180)
                let v = NSHostingView(rootView: bar().hero.foregroundStyle(.white).background(Color(red: 0.3, green: 0.3, blue: 0.42)).environment(\.colorScheme, .dark))
                v.frame = NSRect(x: 0, y: 0, width: ContentView.width, height: ContentView.heroHeight)
                let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded(); wait(0.3)
                let pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: pic); w.close()
                try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-" + name + ".png"))
            }
            r.updateAll = nil; d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        if args[1] == "log" {
            fresh(); let board = NSPasteboard(name: .init(id)), lang = AppLanguage.current.rawValue
            defer { board.releaseGlobally() }
            func copy() -> Bool? { var got: Bool?; r.copyLog(to: board) { got = $0 }; wait(10) { got != nil }; return got }
            r.log = "\n$ silverctl setup\n==> 1/3 secret\n" + (1...40).map { "[12:00:\($0)] \($0) MB\n" }.joined()
            ok("\(lang): copies the masked log", copy() == true && board.string(forType: .string)?.hasPrefix("$ silverctl setup\n==> 1/3 <hidden>\n") == true && board.string(forType: .string)?.hasSuffix("40 MB") == true)
            put("fail", ""); r.log = "secret"
            ok("\(lang): can't mask: says so, what was on the clipboard stays", copy() == false && board.string(forType: .string)?.hasSuffix("40 MB") == true)
            r.log = (1...40).map { "[12:00:\($0)] \($0) MB\n" }.joined()
            let row = NSHostingView(rootView: LogSheet(r: r).header.fixedSize()).fittingSize.width
            ok("\(lang): the buttons fit, \(Int(row)) of 680 wide", row > 100 && row <= 680)
            for (name, copied) in [("copied", true), ("failed", false)] {
                let v = NSHostingView(rootView: LogSheet(r: r, copied: copied).environment(\.colorScheme, .dark))
                v.frame = NSRect(x: 0, y: 0, width: 720, height: 460)
                let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded(); wait(0.3)
                let pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: pic); w.close()
                try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-" + name + ".png"))
            }
            d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        if args[1] == "settings" {
            let lang = AppLanguage.current.rawValue, all = ProcessInfo.processInfo.environment["SILVER_TEST_UNFOLD"] == "1"
            let ready = none + wine + "game=/x/SilverPalaceClient.exe\nlauncher=/x/Launcher.exe\nruntime_lite=1\nd3dmetal_major=4\n"
            let usual = "engine=d3dmetal\ndx=auto\nbg_fps=30\ndl_limit=0\nshader_warm=ask\npad_icons=game\nlog_keep_days=0\nlog_max_gb=0\n"
            func scrolls(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
            /// how far a view with a Form in it scrolls
            func high(_ v: NSView) -> Int { Int(scrolls(v).compactMap { $0.documentView?.frame.height }.max() ?? 0) }
            func open<V: View>(_ view: V, _ size: NSSize) -> NSWindow {
                let v = NSHostingView(rootView: view); v.frame = NSRect(origin: .zero, size: size)
                let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded(); wait(0.6)
                return w
            }
            func panel(_ tab: SettingsTab, height: CGFloat = 440) -> NSWindow {
                open(SettingsPanel(r: r, motionBackground: .constant(false), close: {}, height: height, tab: .constant(tab)), NSSize(width: 780, height: height))
            }
            func scroll(_ tab: SettingsTab) -> Int { let w = panel(tab); defer { w.close() }; return high(w.contentView!) }
            fresh(ready, settings: usual)
            ok("\(lang) settings: what silverctl said got here", !r.game.isEmpty && r.settings["dx"] == "auto", "\(r.status.count) status and \(r.settings.count) settings lines")
            for tab in SettingsTab.allCases {
                let far = scroll(tab)
                ok("\(lang) settings, \(tab): \(far) high\(all ? " with everything open" : "")", far > 0)
                let w = panel(tab, height: CGFloat(max(440, far + 60))), v = w.contentView!
                let pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: pic); w.close()
                try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-\(tab)\(all ? "-open" : "").png"))
            }
            if !all {   // the performance setting when it isn't simply one of the four
                func perf(_ name: String, _ said: String, _ lit: Bool, _ good: (PerfState) -> Bool) {
                    put("perf", said); r.perf = nil; r.loadPerf(); wait(10) { r.perf != nil }
                    ok("\(lang) performance setting, \(name)", r.perf.map(good) ?? false, "\(String(describing: r.perf))")
                    let w = panel(.graphics), v = w.contentView!, pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                    v.cacheDisplay(in: v.bounds, to: pic); w.close()
                    var colored = 0   // the picked button is the only thing with a color up there, also in a window that isn't in front
                    for y in 0..<pic.pixelsHigh / 2 { for x in pic.pixelsWide / 4..<pic.pixelsWide {
                        if let c = pic.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), max(c.redComponent, c.greenComponent, c.blueComponent) - min(c.redComponent, c.greenComponent, c.blueComponent) > 0.3 { colored += 1 }
                    } }
                    ok("\(lang) performance setting, \(name): \(lit ? "the picked button is seen" : "no button looks picked")", lit ? colored > 300 : colored < 30, "\(colored)")
                    try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-perf-\(name).png"))
                }
                perf("own", "perf_mode=custom\nperf_near=balanced\nperf_diff=graphics battery raytracing\n", false) { $0.mode == nil && $0.near == .balanced && $0.differs.count == 3 && $0.ownMix != nil }
                perf("low", "perf_mode=low\nperf_back=1\nperf_pending=1\n", true) { $0.mode == .low && $0.canGoBack && $0.isPending && $0.ownMix == nil }
                perf("none", "perf_mode=none\n", false) { $0.mode == nil && $0.nothingPicked && $0.ownMix == nil }
                try? FileManager.default.removeItem(atPath: home + "/perf"); r.loadPerf()
            }
            if lang == "en" && !all {
                clicks()
                let calm = scroll(.graphics), found = scroll(.game), wineOK = scroll(.advanced)
                fresh(ready, settings: usual.replacingOccurrences(of: "=d3dmetal", with: "=dxmt")); ok("DXMT picked: the engine is open right away", scroll(.graphics) > calm + 100)
                fresh(ready.replacingOccurrences(of: "d3dmetal=4.0\n", with: ""), settings: usual); ok("no D3DMetal: the engine with its download button is open", scroll(.graphics) > calm + 100)
                fresh(none + wine + "launcher=/x/Launcher.exe\n", settings: usual); ok("no game: everything that finds one is open", scroll(.game) > found + 60)
                fresh(ready + "runtime_update=1\n", settings: usual); ok("a new Wine is there: Wine is open", scroll(.advanced) > wineOK + 100)
                fresh(ready, settings: ""); ok("no settings at all: every tab still opens", SettingsTab.allCases.allSatisfy { scroll($0) > 0 })
            }
            d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        if args[1] == "pads" { pads(args[2]); d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1) }
        if args[1] == "bar" {
            fresh()
            let states: [(String, () -> Void)] = [
                ("first", { downloading() }), ("waiting", { downloading(speed: nil) }), ("update", { downloading(target: "1.0.1.0", game: "/x/a.exe") }),
                ("unpacking", { downloading("installing", tenths: 300) }), ("stalled", { downloading("stalled") }), ("scheduled", { downloading("scheduled") })]
            for (name, go) in states {
                go()
                // the card is 330 wide with 12 on both sides, and has room for two lines (statusCard in MainBar.swift)
                let font = NSFont.systemFont(ofSize: 11), room: CGFloat = 330 - 24
                let box = (r.downloadDetail as NSString).boundingRect(with: CGSize(width: room, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
                ok("\(AppLanguage.current.rawValue) \(name): fits the card", box.height < 3 * 13, "\(Int(box.height)) high: \(r.downloadDetail)")
                let v = NSHostingView(rootView: bar().bottomBar.foregroundStyle(.white).background(Color.black).environment(\.colorScheme, .dark))
                v.frame = NSRect(x: 0, y: 0, width: ContentView.width, height: ContentView.barHeight)
                let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded(); wait(0.3)
                let pic = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: pic); w.close()
                try! pic.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-" + name + ".png"))
            }
            d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
        }
        let install = "install-all --accept-d3dmetal"
        let applied = ["mac-check --apply", "mac-check --apply done"]

        fresh(); var w = window()
        press(w); press(w); wait(4) { did().contains(install) }; wait(1)
        ok("one press: recommended settings first, then the whole install, once", did() == applied + [install], "\(did())")
        ok("the screen doesn't come back", d.string(forKey: AppLanguage.chosenKey) != nil && !d.bool(forKey: FirstRunSetup.needKey))
        w.close()

        fresh(); put("fail", ""); w = window(); press(w); wait(4) { did().contains(install) }
        ok("recommended settings fail: installs anyway", did().last == install, "\(did())"); w.close()

        fresh(); r.startInstall(); wait(0.5)
        ok("big button before the license was accepted: opens the screen, installs nothing", did().isEmpty && d.bool(forKey: FirstRunSetup.needKey), "\(did())")
        d.set(true, forKey: Runner.licenseKey); r.startInstall(); wait(4) { !did().isEmpty }
        ok("after it was accepted: installs right away", did() == [install], "\(did())")

        fresh(none + "runtime=silver-wine\nprefix=있음\n"); d.set("ko", forKey: AppLanguage.chosenKey)
        r.startInstall(); w = window(); press(w); wait(4) { did().contains(install) }; wait(0.5)
        let all = (try? String(contentsOfFile: home + "/did", encoding: .utf8)) ?? ""
        ok("used it before, only the license is new: no setting is touched", did() == [install] && !all.contains("set tpshell") && !all.contains("set metalfx") && !d.bool(forKey: FirstRunSetup.keepKey), all); w.close()

        fresh(); r.finishFirstSetup(recommended: false) {}; wait(4) { !did().isEmpty }
        ok("custom settings stay as picked", did() == [install], "\(did())")
        fresh(settings: "engine=dxmt\n"); r.finishFirstSetup(recommended: false) {}; wait(4) { !did().isEmpty }
        ok("dxmt picked: no license, no d3dmetal", did() == ["install-all"] && !d.bool(forKey: Runner.licenseKey), "\(did())")
        fresh("d3dmetal_dl=\nplaytime_sessions=0\n"); r.finishFirstSetup(recommended: false) {}; wait(4) { !did().isEmpty }
        ok("a mac that can't have d3dmetal: no license", did() == ["install-all"], "\(did())")
        fresh("d3dmetal_dl=4,3\nplaytime_sessions=5\n"); r.finishFirstSetup(recommended: true) {}; wait(4) { !did().isEmpty }
        ok("someone who played before keeps their settings", did() == [install], "\(did())")
        fresh(none + wine + "game=/x/SilverPalaceClient.exe\nlauncher=/x/Launcher.exe\n"); var closed = false
        r.finishFirstSetup(recommended: true) { closed = true }; wait(4) { closed }; wait(0.5)
        ok("everything is there already: nothing to install", closed && did() == applied, "\(did())")

        fresh(); let count = MacNotice.unseen.count + (BrowserNotice.isSafari ? 1 : 0), first = r.firstPlayNotice()
        ok("all first notices are one window", (first == nil) == (count == 0) && (first?.text.components(separatedBy: "\n\n").count ?? 0) == count, "\(count)")
        first?.seen(); ok("and it comes once", r.firstPlayNotice() == nil)
        notices(r, first: count)
        print(failed == 0 ? "all good" : "\(failed) failed")
        d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
    }
}
