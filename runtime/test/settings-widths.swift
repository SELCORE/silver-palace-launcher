// how wide the texts in settings get in every language, without opening a window:
//   swift runtime/test/settings-widths.swift
// settings pane: 164 pt sidebar (113 pt for the text, shrinks to 70% at most), pickers next to a label in a row of about 500 pt
import AppKit
let loc = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "app/Localization")
let tabs = ["일반", "그래픽", "게임", "저장 공간", "문제 해결", "고급", "실험"]
let rows: [(String, [String])] = [("DirectX", ["자동", "DX11", "DX12"]), ("버튼 그림", ["게임 기본", "PlayStation", "Xbox"]), ("종류", ["기본", "저사양"]),
    ("업데이트 뒤 미리 데우기", ["물어보기", "알아서", "끄기"]), ("프레임 고정", ["안 함", "30 FPS", "60 FPS", "120 FPS"])]
func width(_ s: String, _ size: CGFloat, _ w: NSFont.Weight) -> CGFloat { (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: w)]).width }
var bad = 0
for l in try! FileManager.default.contentsOfDirectory(atPath: loc.path).filter({ $0.hasSuffix(".lproj") }).sorted() {
    let d = NSDictionary(contentsOf: loc.appendingPathComponent("\(l)/Localizable.strings")) as? [String: String] ?? [:]
    let t = { (k: String) in d[k] ?? k }
    for k in tabs { let w = width(t(k), 13, .medium), ok = w * 0.7 <= 113; if !ok { bad += 1 }; if w > 113 { print("\(l) sidebar \(t(k)): \(Int(w)) pt, drawn at \(Int(11300 / w))%\(ok ? "" : "  CUT OFF")") } }
    for (label, items) in rows {
        let c = NSSegmentedControl(labels: items.map(t), trackingMode: .selectOne, target: nil, action: nil)
        let w = c.intrinsicContentSize.width + width(t(label), 13, .regular) + 12, ok = w <= 500; if !ok { bad += 1 }
        if w > 400 { print("\(l) \(t(label)): \(Int(w)) pt\(ok ? "" : "  TOO WIDE")") }
    }
}
print(bad == 0 ? "ok" : "\(bad) too wide"); exit(bad == 0 ? 0 : 1)
