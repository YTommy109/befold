import Foundation
import Testing

/// Swift → JS の評価が `ViewerScriptPort` を迂回していないこと（TASK-946.2）。
///
/// 迂回した評価は読み込みのゲートもログも通らず、読み込み中に評価すると黙って捨てられる。
/// 呼び出しを足す人が規約を知らなくても落ちるよう、ソースの字句で見る。
struct ViewerScriptPortGuardTests {
    /// 製品コードのターゲット（テスト・スクリプトは対象外）。
    private static let productDirectories = ["befold", "BefoldKit", "BefoldRenderKit", "BefoldQuickLook"]

    /// 呼び出しのトークンと、それを書いてよい唯一のファイル。
    private static let allowed: [(token: String, file: String)] = [
        ("evaluateJavaScript(", "WebKitRenderSurface.swift"),
        ("callAsyncJavaScript(", "WebKitRenderSurface.swift"),
        (".evaluateScript(", "ViewerScriptPort.swift"),
        (".callScript(", "ViewerScriptPort.swift"),
    ]

    @Test("JS の評価を呼ぶのは評価の口とその実装だけ")
    func evaluationGoesThroughThePort() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
        var violations: [String] = []
        var scanned = 0
        for directory in Self.productDirectories {
            let base = packageRoot.appendingPathComponent(directory)
            let files = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
            for case let url as URL in files where url.pathExtension == "swift" {
                scanned += 1
                let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
                for (index, line) in lines.enumerated() {
                    let code = line.trimmingCharacters(in: .whitespaces)
                    guard !code.hasPrefix("//") else { continue }
                    let broken = Self.allowed.filter { code.contains($0.token) && url.lastPathComponent != $0.file }
                    violations += broken.map { "\(directory)/\(url.lastPathComponent):\(index + 1) \($0.token)" }
                }
            }
        }
        // 走査先を取り違えて 0 件を合格にしない。
        #expect(scanned > 100)
        #expect(violations.isEmpty, "\(violations)")
    }
}
