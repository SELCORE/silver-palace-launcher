import AppKit
import SwiftUI

/// The first screen of the app, with the real app code and a fake silverctl.sh (test/first-setup.sh): draws it into a picture, and
/// presses its button.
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
            .filter { $0.hasPrefix("install-all") || $0.hasPrefix("mac-check --apply") || $0.hasPrefix("setup") }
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
        print(failed == 0 ? "all good" : "\(failed) failed")
        d.removePersistentDomain(forName: id); exit(failed == 0 ? 0 : 1)
    }
}
