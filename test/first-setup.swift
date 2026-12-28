import AppKit
import SwiftUI

/// The first screen of the app, with the real app code and a fake silverctl.sh (test/first-setup.sh): draws it into a picture, and
/// presses its button. Then the windows that Game Start and a crash can show: once, not every time.
///   FirstSetup shot <file.png>      FirstSetup flow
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

        ok("crash of unknown cause: told", next(base + "crash_cause=\(now - 90) game\n") != nil)
        let lines = r.log.count
        ok("the next crash: only a line in the log", next(base + "crash_cause=\(now - 60) wine\n") == nil && r.log.count > lines)
        ok("same with another Wine: told once more", next(base.replacingOccurrences(of: "silver-wine", with: "silver-wine-2") + "crash_cause=\(now - 30) game\n") != nil)

        fresh(base); ok("ray tracing crash: told", next(base + "crash_cause=\(now - 90) rt\n") != nil)
        ok("again: not", next(base + "crash_cause=\(now - 80) rt\n") == nil)
        r.crashFix("rt"); wait(5) { r.notice != nil }; _ = close()
        ok("turned off, on again later, crashes: told", next(base + "crash_cause=\(now - 70) rt\n") != nil)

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

    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        defer { d.removePersistentDomain(forName: id) }
        let r = Runner.shared, args = CommandLine.arguments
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

        fresh(); let all = MacNotice.unseen.count + (BrowserNotice.isSafari ? 1 : 0), first = r.firstPlayNotice()
        ok("all first notices are one window", (first == nil) == (all == 0) && (first?.text.components(separatedBy: "\n\n").count ?? 0) == all, "\(all)")
        first?.seen(); ok("and it comes once", r.firstPlayNotice() == nil)
        notices(r, first: all)
        print(failed == 0 ? "all good" : "\(failed) failed")
        d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
    }
}
