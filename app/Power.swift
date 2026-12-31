// Power adapter or battery, and the refresh rate of the display.
import AppKit
import IOKit.ps

enum Power {
    /// The Mac runs on the power adapter (or has no battery)
    static var onAC: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return (type as String) == kIOPSACPowerValue
    }
    @MainActor private static var source: CFRunLoopSource?
    /// macOS calls back whenever the power source info changes (also battery % steps); Runner.powerChanged keeps only
    /// real adapter <-> battery switches.
    @MainActor static func watch() {
        guard source == nil else { return }
        Runner.shared.powerChanged()   // 지금 상태를 기준으로 잡아요
        guard let src = IOPSNotificationCreateRunLoopSource({ _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { Runner.shared.powerChanged() } }
        }, nil)?.takeRetainedValue() else { return }
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
    }
    /// The display's real refresh rate: external monitors can report a wrong maximumFramesPerSecond, the current mode
    /// knows better. ProMotion (variable) reports 0 there, then maximumFramesPerSecond is right.
    static func refreshRate(_ s: NSScreen) -> Int {
        if let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let mode = CGDisplayCopyDisplayMode(CGDirectDisplayID(n.uint32Value)), mode.refreshRate >= 24 {
            return Int(mode.refreshRate.rounded())
        }
        return s.maximumFramesPerSecond
    }
}
