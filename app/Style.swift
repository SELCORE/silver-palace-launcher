// Colours, lamps and buttons every screen shares.
import SwiftUI

// MARK: - 실버 팰리스의 밤: 남보라 바탕, 은빛 글자, 오래된 금빛 선.
enum Ink {
    static let ground   = Color(red: 0.071, green: 0.063, blue: 0.11)
    static let panel    = Color(red: 0.102, green: 0.092, blue: 0.15)
    static let well     = Color(red: 0.047, green: 0.042, blue: 0.078)
    static let rule     = Color.white.opacity(0.075)
    static let silver   = Color(red: 0.86, green: 0.875, blue: 0.9)
    static let dim      = Color(red: 0.58, green: 0.61, blue: 0.67)
    static let faint    = Color(red: 0.42, green: 0.45, blue: 0.5)
    static let ready    = Color(red: 0.47, green: 0.84, blue: 0.62)
    static let waiting  = Color(red: 0.96, green: 0.73, blue: 0.38)
    static let danger   = Color(red: 0.95, green: 0.45, blue: 0.42)
    static let off      = Color(red: 0.27, green: 0.29, blue: 0.33)
}

/// 실버 팰리스 분위기의 장식: 금빛 선과 명조 제목
enum Palace {
    static let gold = Color(red: 0.87, green: 0.77, blue: 0.56)
}

/// 제목 글자: 흰 글씨에 옅은 그림자 (그림 위에서도 읽히게)
struct SilverTitle: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 3, y: 1)
    }
}

extension View { func silverTitle() -> some View { modifier(SilverTitle()) } }

/// 가운데 마름모가 있는 금빛 가는 선
struct Ornament: View {
    var body: some View {
        HStack(spacing: 7) {
            Rectangle().fill(LinearGradient(colors: [Palace.gold.opacity(0), Palace.gold.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
            Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundStyle(Palace.gold.opacity(0.85))
            Rectangle().fill(LinearGradient(colors: [Palace.gold.opacity(0.5), Palace.gold.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

enum LampState { case ready, next, later, warn, bad
    var color: Color {
        switch self { case .ready: Ink.ready; case .next: Ink.waiting; case .later: Ink.off; case .warn: Ink.waiting; case .bad: Ink.danger }
    }
}

struct Lamp: View {
    let state: LampState
    var body: some View {
        ZStack {
            Circle().fill(Ink.well)
            Circle().fill(state.color.opacity(state == .later ? 0.35 : 1)).padding(3)
                .shadow(color: state == .later ? .clear : state.color.opacity(0.55), radius: 5, y: 1)
        }
        .overlay(Circle().strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        .frame(width: 14, height: 14)
        .accessibilityHidden(true)
    }
}

/// 보조 단추: 테두리만 있는 은색 선.
struct Hairline: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(enabled ? Ink.silver : Ink.faint)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(configuration.isPressed ? Color.white.opacity(0.12) : Color.black.opacity(enabled ? 0.25 : 0.1)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(enabled ? 0.18 : 0.06), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// 게임 그림 대신 쓰는 바탕: 흑연 위에 은빛 번짐과 겹친 아치 선. 게임 로고나 키 아트는 쓰지 않아요.
struct Backdrop: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.12, green: 0.10, blue: 0.19), Ink.ground, Color(red: 0.04, green: 0.035, blue: 0.07)]),
                                           startPoint: .zero, endPoint: CGPoint(x: w * 0.4, y: h)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.42, y: -h * 0.35, width: w * 0.9, height: h * 1.1)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.62, green: 0.68, blue: 0.78).opacity(0.22), .clear]),
                                           center: CGPoint(x: w * 0.87, y: h * 0.2), startRadius: 0, endRadius: w * 0.5))
            ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.2, y: h * 0.4, width: w * 0.7, height: h)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.45, green: 0.52, blue: 0.66).opacity(0.12), .clear]),
                                           center: CGPoint(x: w * 0.1, y: h * 0.95), startRadius: 0, endRadius: w * 0.4))
            // 오른쪽에 겹겹이 선 아치
            let base = h * 0.98, cx = w * 0.76
            for i in 0..<9 {
                let r = h * (0.22 + Double(i) * 0.075)
                var p = Path()
                p.move(to: CGPoint(x: cx - r * 0.62, y: base))
                p.addLine(to: CGPoint(x: cx - r * 0.62, y: base - r * 0.9))
                p.addArc(center: CGPoint(x: cx, y: base - r * 0.9), radius: r * 0.62, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: cx + r * 0.62, y: base))
                ctx.stroke(p, with: .color(Ink.silver.opacity(0.11 - Double(i) * 0.009)), lineWidth: i == 0 ? 1.4 : 1)
            }
            // 가로 띠 몇 줄
            for i in 0..<5 {
                let y = h * (0.62 + Double(i) * 0.035)
                var p = Path(); p.move(to: CGPoint(x: w * 0.48, y: y)); p.addLine(to: CGPoint(x: w, y: y))
                ctx.stroke(p, with: .color(Color.white.opacity(0.025)), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// 큰 시작 단추: 공식 사이트의 크림색 단추처럼 밝은 판에 짙은 글씨
struct BigButton: View {
    let title: String
    let enabled: Bool
    var width: CGFloat = 222
    var height: CGFloat = 58
    var fontSize: CGFloat = 19
    let action: () -> Void
    @State private var hover = false

    init(title: String, enabled: Bool, width: CGFloat = 222, height: CGFloat = 58, fontSize: CGFloat = 19, action: @escaping () -> Void) {
        self.title = title; self.enabled = enabled; self.width = width; self.height = height; self.fontSize = fontSize; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: fontSize, weight: .bold))
                .frame(width: width, height: height)
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.7))
                .background(
                    LinearGradient(colors: enabled
                                   ? [Color(red: 0.60, green: 0.58, blue: hover ? 1.0 : 0.96), Color(red: 0.42, green: 0.39, blue: hover ? 0.86 : 0.80)]
                                   : [Color.white.opacity(0.22), Color.white.opacity(0.14)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(enabled ? 0.3 : 0), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .keyboardShortcut(.defaultAction)
        .disabled(!enabled)
        .onHover { hover = $0 }
    }
}
