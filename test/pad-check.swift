// Checks app/PadInfo.swift without the app. test/pad-check.sh compiles the two files together and runs this.
import Foundation

@main struct PadCheckTest {
    static func main() {
        var failed = 0
        func ok(_ name: String, _ good: Bool, _ got: Any? = nil) { print(good ? "  ok   \(name)" : "  FAIL \(name): got \(String(describing: got))"); if !good { failed += 1 } }
        func hid(_ change: [String: Any?] = [:]) -> PadHardware? {
            var p: [String: Any] = ["PrimaryUsagePage": 1, "PrimaryUsage": 5, "Transport": "Bluetooth", "Product": "DualSense Wireless Controller",
                                    "VendorID": 0x054c, "ProductID": 0x0ce6, "SerialNumber": "aa", "LocationID": 7]
            for (k, v) in change { p[k] = v }
            return PadHardware.hid { p[$0] }
        }
        print("== what counts as a controller")
        ok("DualSense on bluetooth", hid()?.link == .bluetooth && hid()?.name == "DualSense Wireless Controller", hid())
        ok("Xbox pads say Bluetooth Low Energy", hid(["Transport": "Bluetooth Low Energy"])?.link == .bluetooth)
        ok("on a cable", hid(["Transport": "USB"])?.link == .usb)
        ok("a virtual one: a controller, connection not known", hid(["Transport": "Virtual"]).map { $0.link == nil } == true)
        ok("no transport at all", hid(["Transport": nil as String?]).map { $0.link == nil } == true)
        ok("joystick", hid(["PrimaryUsage": 4]) != nil)
        ok("mouse", hid(["PrimaryUsage": 2]) == nil); ok("keyboard", hid(["PrimaryUsage": 6]) == nil)
        ok("another page with the same number", hid(["PrimaryUsagePage": 12]) == nil)
        ok("the copy macOS makes for older games", hid(["GCSyntheticDevice": true]) == nil)
        ok("GCSyntheticDevice false is a real one", hid(["GCSyntheticDevice": false]) != nil)
        ok("nothing known", PadHardware.hid { _ in nil } == nil)
        ok("values of the wrong kind", PadHardware.hid { _ in "x" } == nil)
        ok("only the usage known", PadHardware.hid { ["PrimaryUsagePage": 1, "PrimaryUsage": 5][$0] }?.name == "")
        ok("spaces and a zero byte around the name", hid(["Product": " Pad \0"])?.name == "Pad", hid(["Product": " Pad \0"])?.name)
        func cable(_ c: Int, _ s: Int, _ p: Int, at: Int = 7) -> PadHardware? {
            PadHardware.xboxCable { ["bInterfaceClass": c, "bInterfaceSubClass": s, "bInterfaceProtocol": p, "idVendor": 0x045e, "locationID": at, "USB Product Name": "Controller"][$0] }
        }
        ok("Xbox pad on a cable", cable(255, 71, 208)?.link == .usb && cable(255, 71, 208)?.name == "Controller"); ok("Xbox 360", cable(255, 93, 1) != nil)
        ok("other USB things", cable(255, 1, 1) == nil && cable(3, 71, 208) == nil && PadHardware.xboxCable { _ in nil } == nil)
        ok("three interfaces of one pad are one", PadHardware.once([cable(255, 71, 208)!, cable(255, 71, 208)!, cable(255, 71, 208)!]).count == 1)
        ok("two pads in two ports are two", PadHardware.once([cable(255, 71, 208)!, cable(255, 71, 208, at: 8)!]).count == 2)
        ok("one pad as HID and as Xbox cable is one", PadHardware.once([hid(["Transport": "USB"])!, cable(255, 71, 208)!]).count == 1)
        ok("two of the same on bluetooth are two", PadHardware.once([hid()!, hid(["SerialNumber": "bb"])!]).count == 2)

        print("== which is which")
        let sony = (name: "DualSense Wireless Controller", category: "DualSense"), xbox = (name: "Xbox Wireless Controller", category: "Xbox One"), other = (name: "Pad", category: "MFi")
        let bt = hid()!, usb = hid(["Transport": "USB"])!, xb = hid(["Product": "Xbox Wireless Controller", "VendorID": 0x045e, "Transport": "Bluetooth Low Energy"])!
        let stick = hid(["Product": "Flight Stick", "VendorID": 0x044f, "Transport": "USB", "LocationID": 99])!
        func m(_ name: String, _ pads: [(name: String, category: String)], _ hw: [PadHardware], _ links: [PadHardware.Link?], _ rest: [PadHardware] = []) {
            let got = PadHardware.match(pads, hw); ok(name, got.links == links && got.rest == rest, got)
        }
        m("none", [], [], []); m("one", [sony], [bt], [.bluetooth]); m("not in the hardware list", [sony], [], [nil])
        m("two different ones, listed the other way round", [sony, xbox], [xb, usb], [.usb, .bluetooth])
        m("two of the same, one on a cable: not certain", [sony, sony], [bt, usb], [nil, nil])
        m("two of the same, both on bluetooth", [sony, sony], [bt, hid(["SerialNumber": "bb"])!], [.bluetooth, .bluetooth])
        m("only the maker fits", [(name: "PS5", category: "DualSense")], [usb], [.usb])
        m("an Xbox pad of another maker on a cable", [xbox], [PadHardware(name: "PowerA", vendor: 0x20d6, link: .usb, place: "p")], [.usb])
        m("nothing known about it, one is left", [other], [xb], [.bluetooth])
        m("a joystick macOS can't read", [], [stick], [], [stick])
        m("a joystick next to a DualSense stays on its own", [sony], [stick, bt], [.bluetooth], [stick])
        m("a DualSense never takes the joystick's cable", [sony], [stick], [nil], [stick])
        var bad = 0
        for a in 0..<4 { for b in 0..<4 { for c in 0..<4 { for n in 0..<4 {   // every mix: nothing lost, nothing twice
            let hw = Array([bt, usb, xb, stick].enumerated().filter { [a, b, c].contains($0.offset) }.map(\.element))
            let got = PadHardware.match(Array([sony, xbox, other].prefix(n)), hw)
            if got.links.count != min(n, 3) || got.rest.count < hw.count - min(n, 3) || Set(got.rest.map(\.place)).count != got.rest.count { bad += 1 }
        } } } }
        ok("256 mixes: nothing lost, nothing twice", bad == 0, bad)
        #if canImport(IOKit)
        let real = PadHardware.connected(); print("  this mac: \(real.map { "\($0.name.isEmpty ? "?" : $0.name) \($0.link.map { "\($0)" } ?? "unknown")" })")
        #endif
        print(failed == 0 ? "all good" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
    }
}
