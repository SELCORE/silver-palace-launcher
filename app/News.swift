import SwiftUI

/// 메인 화면 오른쪽 판의 글 하나: 공식 사이트 소식(공지·이벤트·뉴스)
struct NewsItem: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let category: String      // announcements, events, news
    let time: Double          // epoch 초 (날짜 표시와 정렬)
    let link: String
}

/// 공식 사이트의 소식 목록을 앱 언어로 가져와요. 사이트에는 로그인 없이 읽는 목록(JSON)이 있고, 글은 사이트의 newsDetail 쪽에서 열려요.
/// 받은 목록은 cache/news-<언어>.json에 두고, 인터넷이 안 될 때는 그것을, 그것도 없으면 공식 실행기가 받아 둔 공지(manifest.json의
/// active·announcements)를 보여 줘요. 30분마다 새로 받아요. 패치 노트 칸은 따로 없어서 제목으로 골라요 (isPatch).
@MainActor
final class OfficialNews: ObservableObject {
    @Published var items: [NewsItem] = []
    @Published var loaded = false

    static let site = "https://silverpalace.elementagames.com"
    /// 사이트 언어 코드: 공식 실행기 코드(ko_KR)를 소문자와 -로 (ko-kr, es-la, zh-tw …)
    var lang: String { AppLanguage.current.officialCode.lowercased().replacingOccurrences(of: "_", with: "-") }
    var siteNewsURL: URL { URL(string: "\(Self.site)/\(lang)/news")! }

    var home: URL {
        AppChannel.home
    }
    var cacheFile: URL { home.appendingPathComponent("cache/news-\(lang).json") }

    func load() async {
        if items.isEmpty, let d = try? Data(contentsOf: cacheFile), let saved = try? JSONDecoder().decode([NewsItem].self, from: d) {
            items = saved
        }
        if let fresh = await fetch(), !fresh.isEmpty {
            items = fresh
            try? FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            Missed.log("keep the news") { try JSONEncoder().encode(fresh).write(to: cacheFile, options: .atomic) }
        } else if items.isEmpty {
            items = manifestItems()
        }
        loaded = true
    }

    /// 사이트 목록 두 쪽 (한 쪽에 10개까지 줘요)
    private func fetch() async -> [NewsItem]? {
        var out: [NewsItem] = []
        for page in 1...2 {
            guard let url = URL(string: "\(Self.site)/server/index.php/home/news_list?lang=\(lang)&page=\(page)&size=10") else { return nil }
            var req = URLRequest(url: url, timeoutInterval: 15)
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (root["code"] as? Int) == 0,
                  let body = root["data"] as? [String: Any],
                  let list = body["list"] as? [[String: Any]] else { return page == 1 ? nil : out }
            for e in list {
                let id = (e["id"] as? String) ?? (e["id"] as? Int).map(String.init) ?? ""
                guard !id.isEmpty, id.allSatisfy(\.isNumber),
                      let title = (e["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { continue }
                let t = (e["show_time"] as? Double) ?? Double(e["show_time"] as? String ?? "") ?? 0
                out.append(NewsItem(id: id, title: title, category: e["category"] as? String ?? "news", time: t,
                                    link: "\(Self.site)/\(lang)/newsDetail?id=\(id)"))
            }
            if (body["total_page"] as? Int ?? 1) <= page { break }
        }
        return out.sorted { $0.time > $1.time }
    }

    /// 공식 실행기의 template/manifest.json (OfficialArt가 cache/art/official에 복사해 둬요): 기간 안의 이벤트·공지 제목과 링크
    private func manifestItems() -> [NewsItem] {
        let f = home.appendingPathComponent("cache/art/official/manifest.json")
        guard let d = try? Data(contentsOf: f),
              let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let modules = root["modules"] as? [String: Any] else { return [] }
        let code = AppLanguage.current.officialCode, now = Date().timeIntervalSince1970 * 1000
        var out: [NewsItem] = []
        for (key, cat) in [("announcements", "announcements"), ("active", "events")] {
            for e in (modules[key] as? [[String: Any]]) ?? [] {
                if let et = e["endTime"] as? Double, et > 0, et < now { continue }
                let langs = e["langs"] as? [String: Any] ?? [:]
                guard let v = (langs[code] ?? langs["en_US"]) as? [String: Any],
                      let title = v["content"] as? String, !title.isEmpty,
                      let link = v["link"] as? String, link.hasPrefix("https://") else { continue }
                let id = URLComponents(string: link)?.queryItems?.first { $0.name == "id" }?.value ?? link
                out.append(NewsItem(id: id, title: title, category: cat, time: ((e["startTime"] as? Double) ?? 0) / 1000, link: link))
            }
        }
        return out.sorted { $0.time > $1.time }
    }

    /// 패치 노트로 볼 글: 제목에 업데이트·패치·점검(그리고 각 언어의 같은 말)이 들어간 글
    static let patchWords = ["업데이트", "패치", "점검", "update", "patch", "maintenance", "hotfix",   // l10n: ignore
                             "アップデート", "パッチ", "メンテナンス", "更新", "維護", "维护", "版本",
                             "อัปเดต", "แพตช์", "ปิดปรับปรุง", "mise à jour", "wartung", "aktualisierung",
                             "actualización", "mantenimiento", "atualização", "manutenção", "обновлен", "патч",
                             "техническ", "pembaruan", "pemeliharaan"]
    static func isPatch(_ n: NewsItem) -> Bool {
        let t = n.title.lowercased()
        return patchWords.contains { t.contains($0) }
    }
    /// 공지 탭: 패치 노트로 고른 글을 뺀 나머지
    var notices: [NewsItem] { items.filter { !Self.isPatch($0) } }
    var patches: [NewsItem] { items.filter(Self.isPatch) }
}

/// 메인 화면 오른쪽 판: 공지 | 패치 노트. 단색 판에 둥근 모서리만 (테두리, 그림자, 그러데이션, 아이콘 없이).
struct NewsPanel: View {
    @ObservedObject var news: OfficialNews
    @AppStorage("newsTab") var tab = 0     // 0 공지, 1 패치 노트
    @AppStorage("newsHidden") var hidden = false   // ×로 닫으면 위쪽 ‘공지’ 단추로 다시 열어요
    @State var hover: String?

    static let width: CGFloat = 360

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                tabButton("공지", 0)
                tabButton("패치 노트", 1)
                Spacer()
                Button { hidden = true } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(false).foregroundStyle(Ink.dim)
                .help("닫기 (위쪽 ‘공지’로 다시 열어요)")
                .padding(.top, -2)
            }
            .padding(.bottom, 8)
            let list = Array((tab == 0 ? news.notices : news.patches).prefix(7))
            if list.isEmpty {
                Text(emptyText)
                    .font(.system(size: 12.5)).foregroundStyle(Ink.dim)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6).padding(.top, 10)
            }
            ForEach(list) { n in row(n) }
            Spacer(minLength: 0)
            Button("공식 사이트에서 모두 보기") { NSWorkspace.shared.open(news.siteNewsURL) }
                .buttonStyle(.plain).focusable(false)
                .font(.system(size: 12)).foregroundStyle(Ink.dim)
                .padding(.horizontal, 6)
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
        .frame(width: Self.width, height: 290, alignment: .topLeading)
        .background(Ink.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var emptyText: String {
        if !news.loaded { return String(localized: "공식 소식을 불러오는 중…") }
        if tab == 0 { return String(localized: "공식 소식을 불러오지 못했어요. 인터넷 연결을 확인해 주세요.") }
        return String(localized: "아직 올라온 패치 노트가 없어요. 공식 업데이트·점검 글이 올라오면 여기에 보여요.")
    }

    func tabButton(_ title: LocalizedStringKey, _ i: Int) -> some View {
        Button { tab = i } label: {
            VStack(spacing: 5) {
                Text(title).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tab == i ? Color.white : Ink.dim)
                Rectangle().fill(tab == i ? Color(red: 0.61, green: 0.58, blue: 0.95) : .clear)
                    .frame(height: 2).clipShape(Capsule())
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
    }

    func row(_ n: NewsItem) -> some View {
        Button { if let u = URL(string: n.link), u.scheme == "https" { NSWorkspace.shared.open(u) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: Self.day(n.time)).font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(Ink.faint).lineLimit(1).fixedSize().frame(minWidth: 40, alignment: .leading)
                Text(kind(n)).font(.system(size: 11)).foregroundStyle(Ink.dim)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(width: 44, alignment: .leading)
                Text(verbatim: n.title).font(.system(size: 12.5)).foregroundStyle(Ink.silver)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).padding(.vertical, 6)
            .background(hover == n.id ? Color.white.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .onHover { hover = $0 ? n.id : (hover == n.id ? nil : hover) }
        .help(n.title)
    }

    func kind(_ n: NewsItem) -> LocalizedStringKey {
        if tab == 1 { return "패치" }
        switch n.category {
        case "announcements": return "공지"
        case "events": return "이벤트"
        default: return "소식"
        }
    }

    static func day(_ t: Double) -> String {
        guard t > 0 else { return "" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("Md")
        // 한국어·독일어 등은 "12. 16." / "16.12."처럼 띄어쓰기와 끝 점이 붙어 칸을 넘쳐요: 빈칸과 끝 점을 빼서 "12.16"으로
        var s = f.string(from: Date(timeIntervalSince1970: t)).replacingOccurrences(of: " ", with: "")
        while s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
