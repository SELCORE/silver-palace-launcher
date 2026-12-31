// The log: the last lines in the main window, and the whole log in its own window.
import SwiftUI

/// Main window, above the bottom bar: the last lines of the log while something runs (download, Game Start, setup), so
/// it is clear where it stops. Hidden with ×, back with ‘로그 보기’ on the left card; ‘전체 보기’ opens the whole log.
struct LiveLogPanel: View {
    @ObservedObject var r: Runner
    let showAll: () -> Void
    let hide: () -> Void
    var lines: [String] {
        r.log.suffix(4000).split(separator: "\n").suffix(6).map(String.init)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 12) {
                Label("실시간 로그", systemImage: "text.alignleft").font(.system(size: 11, weight: .semibold))
                Spacer()
                Button("전체 보기", action: showAll).buttonStyle(.link).tint(.white.opacity(0.85)).font(.system(size: 11))
                Button(action: hide) { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("숨기기")
            }
            .padding(.bottom, 2)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                Text(verbatim: l).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1).truncationMode(.tail)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .frame(maxWidth: 600, alignment: .leading)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16).padding(.bottom, 8)
    }
}

struct LogSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) var dismiss
    @State var copying = false
    @State var copied: Bool?   // 마지막 복사가 됐는지 (nil: 아직 안 눌렀어요)
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    Text(verbatim: r.log.isEmpty ? String(localized: "아직 한 일이 없어요.") : r.log.trimmingCharacters(in: .newlines))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(r.log.isEmpty ? Ink.faint : Ink.silver.opacity(0.9))
                        .lineSpacing(2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    Color.clear.frame(height: 1).id("end")
                }
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Ink.rule))
                .onAppear { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: r.log) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
            if let copied {
                Text(copied ? "복사했어요. 사용자 이름, 이메일, 로그인 키는 가렸어요." : "복사하지 못했어요. 다시 눌러 보세요.")
                    .font(.system(size: 11)).foregroundStyle(copied ? Color.green : Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 720, height: 460)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
    }
    var header: some View {
        HStack {
            Text("기록").font(.system(size: 15, weight: .semibold))
            Spacer()
            Button("복사") {
                copying = true; copied = nil
                r.copyLog { copying = false; copied = $0 }
            }
            .disabled(r.log.isEmpty || copying)
            Button("로그 폴더") { r.run(["logs"], quiet: true) }
            Button("지우기") { r.log = ""; copied = nil }.disabled(r.log.isEmpty)
            Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
        }
    }
}
