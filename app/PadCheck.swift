import SwiftUI
import GameController

/// The controllers of this Mac and what is pressed on them, only while the window is open.
final class PadCheck: ObservableObject {
    struct Button: Identifiable, Equatable { let id: String, name: String, symbol: String?; var value: Float = 0, pressed = false, tried = false }
    struct Stick: Identifiable, Equatable { let id: String, name: String; var x: Float = 0, y: Float = 0, tried = false }
    struct Pad: Identifiable, Equatable { let id: ObjectIdentifier, name: String; var link: PadHardware.Link?, buttons: [Button], sticks: [Stick] }

    @Published private(set) var pads: [Pad] = []
    /// connected, but macOS can't read the buttons
    @Published private(set) var unread: [PadHardware] = []
    /// macOS needs a moment before it hands over the controllers
    @Published private(set) var looking = true

    private final class Source {
        let controller: GCController, buttons: [(id: String, input: GCControllerButtonInput)], sticks: [(id: String, input: GCControllerDirectionPad)]
        /// pressed since the last picture, so a short tap isn't missed between two of them
        var hit = Set<String>()
        init(_ c: GCController) {
            controller = c
            let p = c.physicalInputProfile
            // the four directions of a pad or stick are listed as buttons too
            let parts = Set(p.allDpads.flatMap { [$0.up, $0.down, $0.left, $0.right] }.map(ObjectIdentifier.init))
            let first = [GCInputButtonA, GCInputButtonB, GCInputButtonX, GCInputButtonY, GCInputLeftShoulder, GCInputRightShoulder, GCInputLeftTrigger,
                         GCInputRightTrigger, GCInputLeftThumbstickButton, GCInputRightThumbstickButton, GCInputButtonOptions, GCInputButtonMenu, GCInputButtonHome]
            var seen = Set<ObjectIdentifier>()   // one button can have several names
            let keys = p.buttons.keys.sorted { (first.firstIndex(of: $0) ?? first.count, $0) < (first.firstIndex(of: $1) ?? first.count, $1) }
            var all = keys.compactMap { k in p.buttons[k].map { (id: k, input: $0) } }
                .filter { !parts.contains(ObjectIdentifier($0.input)) && seen.insert(ObjectIdentifier($0.input)).inserted }
            if let d = p.dpads[GCInputDirectionPad] { all += [("up", d.up), ("down", d.down), ("left", d.left), ("right", d.right)] }
            buttons = all
            sticks = [GCInputLeftThumbstick, GCInputRightThumbstick].compactMap { k in p.dpads[k].map { (id: k, input: $0) } }
        }
        func note() { for b in buttons where b.input.isPressed { hit.insert(b.id) } }
        /// macOS keeps some buttons for itself (Home opens Launchpad, Share takes a picture). Not while they are being tried.
        func gestures(_ state: GCControllerElement.SystemGestureState) { for b in buttons { b.input.preferredSystemGestureState = state } }
    }
    private var sources: [ObjectIdentifier: Source] = [:]
    private var timer: Timer?
    // times, not ticks: on a busy Mac the timer comes far less often than it was asked to
    private var began = Date(), looked = Date()
    private var waiting: [String: Date] = [:]   // since when this hardware is there without its buttons
    private let controllers: () -> [GCController], hardware: () -> [PadHardware]

    init(controllers: @escaping () -> [GCController] = GCController.controllers, hardware: @escaping () -> [PadHardware] = PadHardware.connected) {
        self.controllers = controllers; self.hardware = hardware
    }
    deinit { timer?.invalidate() }

    func start() {
        guard timer == nil else { return }
        began = Date(); looking = true; look()
        let t = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    func stop() {
        timer?.invalidate(); timer = nil
        for s in sources.values { leave(s) }
        sources = [:]; pads = []; unread = []; waiting = [:]
    }
    private func leave(_ s: Source) { s.controller.physicalInputProfile.valueDidChangeHandler = nil; s.gestures(.enabled) }

    private func tick() {
        if abs(looked.timeIntervalSinceNow) >= 1 { look() }
        draw()
    }

    /// Once a second: what came and what went.
    func look() {
        looked = Date()
        let now = controllers(), ids = now.map(ObjectIdentifier.init)
        for (id, s) in sources where !ids.contains(id) { leave(s); sources[id] = nil }
        for c in now where sources[ObjectIdentifier(c)] == nil {
            let s = Source(c); sources[ObjectIdentifier(c)] = s
            s.gestures(.disabled)
            c.physicalInputProfile.valueDidChangeHandler = { [weak s] _, _ in s?.note() }   // on the main queue (GCController.handlerQueue)
        }
        let found = PadHardware.match(now.map { ($0.vendorName ?? "", $0.productCategory) }, hardware())
        var next: [Pad] = []
        for (c, link) in zip(now, found.links) {
            let id = ObjectIdentifier(c)
            guard let s = sources[id] else { continue }
            var pad = pads.first { $0.id == id } ?? Pad(id: id, name: c.vendorName ?? c.productCategory, link: link, buttons: s.buttons.map {
                Button(id: $0.id, name: $0.input.localizedName ?? $0.id, symbol: $0.input.sfSymbolsName)
            }, sticks: s.sticks.map { Stick(id: $0.id, name: $0.input.localizedName ?? $0.id) })
            pad.link = link; next.append(pad)
        }
        // a controller that was just connected shows up in the hardware first: only after three seconds it counts as not readable
        waiting = Dictionary(uniqueKeysWithValues: found.rest.map { ($0.place, waiting[$0.place] ?? looked) })
        let dumb = found.rest.filter { looked.timeIntervalSince(waiting[$0.place] ?? looked) >= 3 }
        let wait = next.isEmpty && dumb.isEmpty && (looked.timeIntervalSince(began) < 2 || !found.rest.isEmpty)
        if pads != next { pads = next }
        if unread != dumb { unread = dumb }
        if looking != wait { looking = wait }
    }

    /// What is pressed right now. The screen only hears of it when something changed.
    func draw() {
        for i in pads.indices {
            guard let s = sources[pads[i].id] else { continue }
            s.note()
            var p = pads[i]
            for (n, b) in s.buttons.enumerated() {
                p.buttons[n].value = b.input.value; p.buttons[n].pressed = s.hit.contains(b.id)
                if p.buttons[n].pressed { p.buttons[n].tried = true }
            }
            for (n, d) in s.sticks.enumerated() {
                let x = d.input.xAxis.value, y = d.input.yAxis.value
                p.sticks[n].x = x; p.sticks[n].y = y
                if x * x + y * y > 0.5 { p.sticks[n].tried = true }
            }
            s.hit = []
            if p != pads[i] { pads[i] = p }
        }
    }
}

/// Settings > Game > Controller: is the controller there, how is it connected, do its buttons work. This is what macOS sees,
/// the game gets its controllers through Wine: the text says so.
struct PadCheckSheet: View {
    @ObservedObject var r: Runner
    @StateObject var check = PadCheck()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("컨트롤러 확인").font(.system(size: 15, weight: .semibold))
            Text("버튼을 누르고 스틱을 움직여 보세요. 눌러 본 버튼에는 초록 테두리가 남아요.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(check.pads) { PadCard(pad: $0) }
                    ForEach(check.unread, id: \.place) { p in
                        VStack(alignment: .leading, spacing: 6) {
                            PadHead(name: p.name, link: p.link)
                            Text("맥에 연결은 됐지만 macOS가 버튼을 읽지 못해요. 게임에서는 될 수도 있어요.")
                                .font(.system(size: 12)).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                        }
                        .modifier(PadPlate())
                    }
                    if check.looking {
                        ProgressView().controlSize(.small).padding(.top, 60)
                        Text("컨트롤러를 찾는 중이에요.").font(.system(size: 12))
                    } else if check.pads.isEmpty && check.unread.isEmpty { nothing }
                }
                .frame(maxWidth: .infinity)
            }
            Text("맥이 보는 모습이에요. 여기서 잘 돼도 게임에서는 안 될 수 있어요. 게임에서만 안 되면 문제 보고를 보내 주세요.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20)
        .frame(width: 560, height: 420)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
        .environment(\.colorScheme, .dark)
        .onAppear { check.start() }
        .onDisappear { check.stop() }
        .onChange(of: r.gameRunning) { _, on in if on { dismiss() } }   // the game has the controller for itself
    }

    private var nothing: some View {
        VStack(spacing: 8) {
            Image(systemName: "gamecontroller").font(.system(size: 30)).foregroundStyle(Ink.dim)
            Text("연결된 컨트롤러가 없어요").font(.system(size: 13, weight: .semibold))
            Text("USB로 꽂거나 Bluetooth 설정에서 연결하면 바로 여기에 나타나요.")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button("Bluetooth 설정 열기") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!) }
        }
        .padding(.top, 40)
    }
}

private struct PadPlate: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
    }
}

/// Name and connection
private struct PadHead: View {
    let name: String, link: PadHardware.Link?
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "gamecontroller.fill").foregroundStyle(Palace.gold)
            (name.isEmpty ? Text("컨트롤러") : Text(verbatim: name)).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Group {
                switch link {
                case .bluetooth: Text("블루투스")
                case .usb: Text(verbatim: "USB")
                case nil: Text("연결 방식 모름")
                }
            }
            .font(.system(size: 11, weight: .medium)).fixedSize().padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.1)))
        }
    }
}

private struct PadCard: View {
    let pad: PadCheck.Pad
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PadHead(name: pad.name, link: pad.link)
            HStack(alignment: .top, spacing: 16) {
                WrapRow(spacing: 6, lineSpacing: 6) { ForEach(pad.buttons) { key($0) } }
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(pad.sticks) { stick($0) }
            }
        }
        .modifier(PadPlate())
    }

    private func edge(_ tried: Bool) -> Color { tried ? Ink.ready : Color.white.opacity(0.18) }

    private func key(_ b: PadCheck.Button) -> some View {
        Group {
            if let s = b.symbol, NSImage(systemSymbolName: s, accessibilityDescription: nil) != nil { Image(systemName: s).font(.system(size: 16)) }
            else { Text(verbatim: b.name).font(.system(size: 11)).padding(.horizontal, 6) }
        }
        .foregroundStyle(b.pressed ? Ink.well : Ink.silver)
        .frame(minWidth: 36, minHeight: 30)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Ink.ready.opacity(b.pressed ? 1 : Double(b.value) * 0.6)))   // a trigger fills up
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(edge(b.tried)))
        .help(Text(verbatim: b.name))
        .accessibilityElement().accessibilityLabel(Text(verbatim: b.name)).accessibilityAddTraits(b.pressed ? .isSelected : [])
    }

    private func stick(_ s: PadCheck.Stick) -> some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.05))
            Circle().strokeBorder(edge(s.tried))
            Circle().fill(Ink.silver).frame(width: 14, height: 14).offset(x: CGFloat(s.x) * 24, y: CGFloat(-s.y) * 24)
        }
        .frame(width: 66, height: 66)
        .help(Text(verbatim: s.name))
        .accessibilityElement().accessibilityLabel(Text(verbatim: s.name))
    }
}
