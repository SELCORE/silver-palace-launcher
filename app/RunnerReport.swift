// Runner: the log lines the app adds itself, copying the log, problem reports.
import SwiftUI

extension Runner {
    // MARK: 실시간 로그 (받기와 게임시작이 어디까지 갔는지)
    /// 시각을 붙여 로그에 한 줄 더해요
    func logLine(_ text: String) {
        log += "[" + Date().formatted(date: .omitted, time: .standard) + "] " + text + "\n"
    }
    /// 기록을 개인 정보를 가리고 복사해요. 가리지 못하면 복사하지 않고, 클립보드에 있던 것도 그대로 둬요.
    func copyLog(to board: NSPasteboard = .general, done: @escaping (Bool) -> Void) {
        let text = log.trimmingCharacters(in: .newlines), script = script
        Task {
            let masked = await Task.detached { LogCopy.masked(text, script: script) }.value
            guard let masked else { done(false); return }
            board.clearContents()
            done(board.setString(masked, forType: .string))
        }
    }

    // MARK: 문제 보고
    /// 멈추거나 튕긴 순간 런처가 떠 둔 보고서 (2시간 안의 것): "<때> <종류> <zip>"
    var recentIncident: (at: Date, kind: String, zip: String)? {
        let f = (status["incident"] ?? "").split(separator: " ", maxSplits: 2).map(String.init)
        guard f.count == 3, let t = Double(f[0]), Date().timeIntervalSince1970 - t < 7200,
              FileManager.default.fileExists(atPath: f[2]) else { return nil }
        return (Date(timeIntervalSince1970: t), f[1], f[2])
    }
    /// 문제 보고 창: 2시간 안에 멈춤·크래시 순간을 떠 둔 보고서가 있으면 그걸 써요 (그 뒤 로그가 바뀌거나 지워져도 그때 것이 남아요)
    func makeReport(fresh: Bool = false) {
        if !fresh, let inc = recentIncident {
            let txt = String(inc.zip.dropLast(4)) + ".txt"
            if let text = try? String(contentsOfFile: txt, encoding: .utf8) {
                report = ReportDraft(title: "Problem report (v\(appVersion))", text: text, path: txt, zip: inc.zip, incidentAt: inc.at)
                return
            }
        }
        run(["report", "--app", appPath], quiet: true) { out, _ in
            guard let path = Runner.parse(out)["report"],
                  let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                self.showNotice(String(localized: "문제 보고서를 만들지 못했어요."))
                return
            }
            let zip = Runner.parse(out)["report_zip"].flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
            self.report = ReportDraft(title: "Problem report (v\(self.appVersion))", text: text, path: path, zip: zip)
        }
    }

    /// 보고서 zip을 베타 서버를 거쳐 디스코드 보고 채널에 올려요 (베타 앱, 누를 때만). done(보고서 번호 또는 nil, 오류)
    func uploadReport(_ zip: String, note: String, done: @escaping (String?, String?) -> Void) {
        run(["report-upload", zip, note], quiet: true) { out, ok in
            if ok, let r = Runner.parse(out)["report_upload"], r.hasPrefix("ok") {
                done(String(r.dropFirst(2)).trimmingCharacters(in: .whitespaces), nil); return
            }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            done(nil, msg ?? String(localized: "보고서를 보내지 못했어요."))
        }
    }
}
