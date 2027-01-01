import Foundation
#if canImport(IOKit)
import IOKit
#endif

/// Which controllers are plugged into or paired with this Mac, and which of them are on Bluetooth. The GameController
/// framework reads the buttons but doesn't say how a controller is connected, so that part comes from the list of hardware
/// (IOKit). Only looks at the list and opens nothing, so macOS asks for no permission.
/// No app in here: test/pad-check.sh checks it by itself.
struct PadHardware: Equatable {
    enum Link { case bluetooth, usb }
    let name: String, vendor: Int, link: Link?
    /// tells two of the same model apart. Has the serial number in it: never show or log it
    let place: String

    /// An entry of the class IOHIDDevice. nil: not a controller, or the copy of one that macOS makes for older games.
    static func hid(_ p: (String) -> Any?) -> PadHardware? {
        guard p("PrimaryUsagePage") as? Int == 1, let use = p("PrimaryUsage") as? Int, use == 4 || use == 5,   // joystick, gamepad
              p("GCSyntheticDevice") as? Bool != true else { return nil }
        let how = p("Transport") as? String ?? "", at = p("LocationID") as? Int ?? 0, vendor = p("VendorID") as? Int ?? 0
        let link: Link? = how.hasPrefix("Bluetooth") ? .bluetooth : how == "USB" ? .usb : nil   // also "Bluetooth Low Energy"
        return PadHardware(name: clean(p("Product")), vendor: vendor, link: link,
                           place: link == .usb ? "usb \(at)" : "\(how) \(vendor) \(p("ProductID") as? Int ?? 0) \(p("SerialNumber") as? String ?? "") \(at)")
    }
    /// An entry of the class IOUSBHostInterface: Xbox controllers on a cable speak their own language and are no HID device.
    static func xboxCable(_ p: (String) -> Any?) -> PadHardware? {
        guard p("bInterfaceClass") as? Int == 255, let sub = p("bInterfaceSubClass") as? Int, let proto = p("bInterfaceProtocol") as? Int,
              (sub, proto) == (71, 208) || (sub, proto) == (93, 1) else { return nil }   // Xbox One and newer, Xbox 360
        return PadHardware(name: clean(p("USB Product Name")), vendor: p("idVendor") as? Int ?? 0, link: .usb, place: "usb \(p("locationID") as? Int ?? 0)")
    }
    private static func clean(_ name: Any?) -> String { (name as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)) }

    /// One controller can have several entries.
    static func once(_ all: [PadHardware]) -> [PadHardware] {
        var seen = Set<String>()
        return all.filter { seen.insert($0.place).inserted }
    }

    /// Puts the controllers macOS can read (name and category from the GameController framework) next to the hardware.
    /// links: how each is connected, nil when that isn't certain, like two of the same model with only one on a cable.
    /// rest: hardware whose buttons macOS doesn't read.
    static func match(_ pads: [(name: String, category: String)], _ hardware: [PadHardware]) -> (links: [Link?], rest: [PadHardware]) {
        var links = [Link?](repeating: nil, count: pads.count), open = Set(pads.indices), left = Set(hardware.indices)
        let makers = pads.map { maker($0.name + " " + $0.category) }
        let ways: [(Int, Int) -> Bool] = [
            { i, h in !hardware[h].name.isEmpty && hardware[h].name.lowercased() == pads[i].name.lowercased() },
            { i, h in makers[i] == hardware[h].vendor },
            { i, _ in makers[i] == nil || makers[i] == 0x045e },   // other makers build Xbox controllers too
        ]
        for fits in ways {
            let free = left   // decided on what was free before this round, or the last of two would look certain
            for i in pads.indices where open.contains(i) {
                let could = free.filter { fits(i, $0) }.sorted()
                guard let h = could.first(where: left.contains) else { continue }
                open.remove(i); left.remove(h)
                links[i] = could.allSatisfy { hardware[$0].link == hardware[h].link } ? hardware[h].link : nil
            }
        }
        return (links, left.sorted().map { hardware[$0] })
    }
    private static func maker(_ text: String) -> Int? {
        let t = text.lowercased()
        if t.contains("dualsense") || t.contains("dualshock") { return 0x054c }
        if t.contains("xbox") { return 0x045e }
        if t.contains("switch") || t.contains("joy-con") { return 0x057e }
        return nil
    }

    #if canImport(IOKit)
    static func connected() -> [PadHardware] {
        once(entries("IOHIDDevice", hid) + entries("IOUSBHostInterface", xboxCable))
    }
    private static func entries(_ kind: String, _ read: ((String) -> Any?) -> PadHardware?) -> [PadHardware] {
        var list: io_iterator_t = 0, out: [PadHardware] = []
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kind), &list) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(list) }
        while case let e = IOIteratorNext(list), e != 0 {
            defer { IOObjectRelease(e) }
            // the name of a USB device stands one step up, at the device the interface belongs to
            let up = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
            if let pad = read({ key in
                key.hasPrefix("USB ") ? IORegistryEntrySearchCFProperty(e, kIOServicePlane, key as CFString, kCFAllocatorDefault, up)
                    : IORegistryEntryCreateCFProperty(e, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }) { out.append(pad) }
        }
        return out
    }
    #endif
}
