// Beta app only: the personal code for the beta server.
import SwiftUI

/// 베타 앱만: 베타 서버(Cloudflare)에서 베타 런처와 베타 Wine을 받을 때 쓰는 개인 코드. 데이터 폴더의 .beta-code에 나만 읽게 저장하고
/// silverctl beta-code로 서버에 맞는지 물어봐요. 코드는 화면과 기록에 다시 보이지 않아요.
/// 베타 코드 저장과 확인 (설정 > 일반 칸과 처음 켤 때 뜨는 창이 같이 써요). 코드는 데이터 폴더의 .beta-code(600)에만 둬요.
@MainActor enum BetaCode {
    static var file: URL { AppChannel.home.appendingPathComponent(".beta-code") }
    static func save(_ code: String) {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let fm = FileManager.default
        try? fm.createDirectory(at: AppChannel.home, withIntermediateDirectories: true)
        fm.createFile(atPath: file.path, contents: Data((c + "\n").utf8), attributes: [.posixPermissions: 0o600])
        Missed.log("make the beta code file private") { try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
    }
    /// ok, missing, bad, offline, none(베타 앱 아님)
    static func check(_ r: Runner, then: @escaping (String) -> Void) {
        r.run(["beta-code"], quiet: true) { out, _ in
            let v = Runner.parse(out)["beta_code"] ?? ""
            DispatchQueue.main.async { then(v) }
        }
    }
    @ViewBuilder static func stateText(_ state: String) -> some View {
        switch state {
        case "ok": Text("맞는 코드예요").foregroundStyle(.green)
        case "bad": Text("서버가 이 코드를 받지 않아요").foregroundStyle(.red)
        case "missing": Text("코드를 넣어 주세요").foregroundStyle(.secondary)
        case "offline": Text("베타 서버에 닿지 않아요").foregroundStyle(.orange)
        default: EmptyView()
        }
    }
}

struct BetaCodeSection: View {
    @ObservedObject var r: Runner
    @State var code = ""
    @State var state = ""   // ok, missing, bad, offline

    var body: some View {
        Section {
            SecureField("베타 코드", text: $code)
            HStack {
                Button("저장하고 확인") { save() }.disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || r.busy)
                Button("확인만") { check() }.disabled(r.busy)
                Spacer()
                BetaCode.stateText(state)
            }
        } header: {
            Text("베타 코드")
        } footer: {
            FoldNote(lines: ["베타 앱은 베타 서버에서만 업데이트와 Wine을 받아요. 받은 코드는 이 맥에만 저장돼요."])
        }
        .onAppear { check() }
    }

    func save() { BetaCode.save(code); code = ""; check() }
    func check() { BetaCode.check(r) { state = $0 } }
}

/// 베타 앱을 켰는데 코드가 없거나 틀리면 창 가운데에 뜨는 입력 창 (오프라인이면 띄우지 않아요). ‘나중에’를 누르면 이번에는 닫혀요.
struct BetaCodeSheet: View {
    @ObservedObject var r: Runner
    @Binding var isPresented: Bool
    @State var code = ""
    @State var state: String
    @State var checking = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "key.fill").font(.system(size: 30)).foregroundStyle(.secondary)
            Text("베타 코드를 넣어 주세요").font(.title3.weight(.semibold))
            Text("디스코드에서 /betacode로 받은 코드예요. 코드가 있어야 베타 업데이트와 베타 Wine을 받아요.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            SecureField("베타 코드", text: $code).textFieldStyle(.roundedBorder).frame(width: 300).onSubmit { save() }
            HStack(spacing: 6) {
                if checking { ProgressView().controlSize(.small) }
                BetaCode.stateText(state == "missing" ? "" : state)
            }.frame(height: 18)
            if AppChannel.translocated {
                Text("이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요.")
                    .font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("나중에") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button("확인") { save() }.keyboardShortcut(.defaultAction)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || checking)
            }
        }
        .padding(28)
        .frame(width: 420)
    }

    func save() {
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !checking else { return }
        BetaCode.save(code); code = ""; checking = true
        BetaCode.check(r) { v in
            checking = false; state = v
            if v == "ok" { isPresented = false; r.checkUpdate(force: true) }
        }
    }
}
