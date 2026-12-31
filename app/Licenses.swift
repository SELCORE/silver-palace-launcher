import SwiftUI

/// Settings > General > open source licenses: the texts build-app.sh put into the app (app/licenses.sh), then the ones
/// the installed Silver Wine carries in share/licenses. Read only, nothing is downloaded.
struct LicensesSheet: View {
    let wine: String
    @Environment(\.dismiss) private var dismiss
    @State private var docs: [Doc] = []
    @State private var picked: Doc.ID?
    @State private var text = ""

    struct Doc: Identifiable {
        let url: URL, name: String
        var id: URL { url }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("오픈 소스 라이선스").font(.system(size: 15, weight: .semibold))
            HStack(spacing: 10) {
                List(docs, selection: $picked) { Text(verbatim: $0.name).lineLimit(1).truncationMode(.middle).help(Text(verbatim: $0.name)) }
                    .scrollContentBackground(.hidden).frame(width: 210)
                TextEditor(text: .constant(text))
                    .font(.system(size: 11, design: .monospaced)).scrollContentBackground(.hidden).padding(8)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
            HStack { Spacer(); Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20)
        .frame(width: 760, height: 520)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
        .environment(\.colorScheme, .dark)
        .onAppear { docs = Self.all(wine: wine); picked = docs.first?.id }
        .onChange(of: picked) { _, id in text = id.map(Self.read) ?? "" }
    }

    static func all(wine: String) -> [Doc] {
        let own = files(Bundle.main.resourceURL?.appendingPathComponent("licenses"))
            .map { Doc(url: $0, name: String($0.deletingPathExtension().lastPathComponent.dropFirst(2))) }   // "1-Name.txt"
        let parts = files(URL(fileURLWithPath: wine)).flatMap { part in
            files(part).map { Doc(url: $0, name: "Silver Wine: \(part.lastPathComponent)/\($0.lastPathComponent)") }
        }
        return own + parts
    }
    /// What is in a folder, sorted by name; empty when it isn't there (no Wine yet)
    private static func files(_ dir: URL?) -> [URL] {
        guard let dir, let all = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) else { return [] }
        return all.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    static func read(_ url: URL) -> String {
        guard let d = try? Data(contentsOf: url) else { return url.path }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
    }
}
