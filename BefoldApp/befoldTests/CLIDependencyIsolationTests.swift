import Testing

/// befold-cli が viewer のリソースと JS ブリッジを持つ BefoldKit にリンクしないことを見る（TASK-955）。
///
/// CLI が使う型は BefoldCore に置いてある。BefoldCLI の依存へ BefoldKit を足しても
/// ビルドは通り、CLI が黙って viewer.html や mermaid.min.js ごとリンクする形に戻るため、
/// 推移的な依存をここで落とす。Package.swift と project.yml の両方を見る。
@Suite
struct CLIDependencyIsolationTests {
    private static func transitiveTargets(of root: String, in manifest: [String: Set<String>]) -> Set<String> {
        var seen: Set<String> = []
        var pending = [root]
        while let target = pending.popLast() {
            for dependency in manifest[target] ?? [] where dependency.hasPrefix("target:") {
                let name = String(dependency.dropFirst("target:".count))
                if seen.insert(name).inserted { pending.append(name) }
            }
        }
        return seen
    }

    @Test("befold-cli の推移的な依存に BefoldKit が無い", arguments: ["Package.swift", "project.yml"])
    func cliDoesNotDependOnBefoldKit(manifestName: String) throws {
        let manifest = manifestName == "Package.swift"
            ? try BuildManifests.packageDependencies()
            : try BuildManifests.projectDependencies()

        let targets = Self.transitiveTargets(of: "befold-cli", in: manifest)

        // 読み取りが壊れていないことの下限チェック（空集合で通さない）。
        #expect(targets.contains("BefoldCore"))
        #expect(!targets.contains("BefoldKit"), "befold-cli の推移的な依存: \(targets.sorted())")
    }
}
