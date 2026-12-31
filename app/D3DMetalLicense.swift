// Apple's license, shown before D3DMetal is downloaded.
import SwiftUI

/// D3DMetal을 받기 전에 Apple 사용권을 보여 주고 동의를 받아요 (Apple 사용권 2A(iii): 돈을 받지 않는 배포만 허락돼요)
struct D3DMetalLicenseSheet: View {
    @ObservedObject var r: Runner
    let ver: String
    var readOnly = false   // 처음 설정 화면: 읽기만 하고, 동의는 그 화면의 단추로 해요
    var translator = false   // 같은 압축(판 4)에서 D3DMetal 대신 arm64 Wine에서 쓸 Apple 번역기를 가져와요
    @Environment(\.dismiss) var dismiss
    @State var text = ""
    @State var failed = false
    @State var agreed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: (translator ? String(localized: "Apple 사용권 (Apple 번역기)") : String(localized: "Apple 사용권 (D3DMetal)")) + (ver == "4" ? " 4.0 beta" : " 3.0"))
                .font(.system(size: 15, weight: .semibold))
            Text(translator ? "Apple 번역기는 Apple의 Game Porting Toolkit에 든 파일이에요. 이 런처는 Apple 사용권에 따라 고치지 않은 파일을 돈을 받지 않고 나눠 줘요. 받기 전에 아래 사용권을 읽어 주세요."
                            : "D3DMetal은 Apple의 Game Porting Toolkit에 든 파일이에요. 이 런처는 Apple 사용권에 따라 고치지 않은 파일을 돈을 받지 않고 나눠 줘요. 받기 전에 아래 사용권을 읽어 주세요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(verbatim: text.isEmpty ? (failed ? String(localized: "Apple 사용권을 받지 못했어요.") : String(localized: "불러오는 중…")) : text)
                    .font(.system(size: 11)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
            if !readOnly { Toggle("Apple 사용권을 읽었고 동의해요", isOn: $agreed).disabled(text.isEmpty) }
            HStack {
                Spacer()
                Button(readOnly ? "닫기" : "취소") { dismiss() }.keyboardShortcut(.cancelAction)
                if !readOnly {
                    Button("동의하고 받기") { if translator { r.getAppleTranslator() } else { r.run(["get-d3dmetal", "--accept", ver]) }; dismiss() }
                        .keyboardShortcut(.defaultAction).disabled(!agreed || text.isEmpty || r.busy)
                }
            }
        }
        .padding(20)
        .frame(width: 640, height: 520)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
        .onAppear {
            r.run(["d3dmetal-license", ver], quiet: true) { out, ok in
                if ok, !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = out } else { failed = true }
            }
        }
    }
}
