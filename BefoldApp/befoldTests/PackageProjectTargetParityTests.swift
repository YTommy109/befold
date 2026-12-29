import Foundation
import Testing

/// Package.swift（swift test 経路）と project.yml（xcodebuild 経路）のターゲット構成が
/// 黙ってずれないようにする。片方にだけターゲットを足すと、そのターゲットに依存する
/// テストがもう一方の経路で丸ごとビルド不能になる（実測: BefoldTestSupport が
/// project.yml に無く、befoldTests が `unable to resolve module dependency` で
/// 1 本も走っていなかった。TASK-439）。
///
/// 意図的なずれは下の 2 つの許容集合に明記し、それ以外のずれは失敗させる。
@Suite
struct PackageProjectTargetParityTests {
    /// project.yml にだけ存在してよいターゲット。
    /// BefoldQuickLook は appex であり SwiftPM ではビルドできない。
    private static let projectOnlyTargets: Set<String> = ["BefoldQuickLook"]

    /// Package.swift にだけ存在してよいターゲット。
    /// **空であること自体が担保。** かつては befoldCLITests がここに居た(CLI ロジックが
    /// 実行ファイルターゲットにあり、Xcode は plain tool を TEST_HOST にできないため)。
    /// TASK-456 でロジックを BefoldCLI framework へ移して解消した。ここへ何かを足したく
    /// なったら、それは片方の経路でテストが丸ごと走らなくなるということ。
    private static let packageOnlyTargets: Set<String> = []

    private static func appDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // befoldTests/
            .deletingLastPathComponent() // BefoldApp/
    }

    private static func lines(of fileName: String) throws -> [String] {
        let url = appDirectory().appendingPathComponent(fileName)
        return try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
    }

    /// `.target(` / `.executableTarget(` / `.testTarget(` の直後の `name:` を拾う。
    private static func packageTargetNames(
        calls: Set<String> = [".target(", ".executableTarget(", ".testTarget("]
    ) throws -> Set<String> {
        let lines = try lines(of: "Package.swift")
        var names: Set<String> = []
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard calls.contains(trimmed), index + 1 < lines.count else { continue }
            let next = lines[index + 1].trimmingCharacters(in: .whitespaces)
            guard next.hasPrefix("name: \""), let name = next.split(separator: "\"").dropFirst().first
            else { continue }
            names.insert(String(name))
        }
        return names
    }

    /// トップレベルの `targets:` 配下にある 2 スペースインデントのキーを拾う。
    /// `schemes:` 配下の `targets:` はインデントが深いため混ざらない。
    private static func projectTargetNames() throws -> Set<String> {
        let lines = try lines(of: "project.yml")
        guard let start = lines.firstIndex(of: "targets:") else { return [] }
        var names: Set<String> = []
        for line in lines[(start + 1)...] {
            if !line.isEmpty, !line.hasPrefix(" ") { break }
            guard line.hasPrefix("  "), !line.hasPrefix("   "), line.hasSuffix(":") else { continue }
            names.insert(String(line.dropFirst(2).dropLast()))
        }
        return names
    }

    @Test("Package.swift と project.yml のターゲット構成が一致する（既知の例外を除く）")
    func targetSetsMatchExceptKnownExceptions() throws {
        let packageTargets = try Self.packageTargetNames()
        let projectTargets = try Self.projectTargetNames()

        // パースが壊れていないことの下限チェック（空集合同士の一致で通さない）。
        #expect(packageTargets.contains("BefoldTestSupport"))
        #expect(projectTargets.contains("BefoldTestSupport"))

        #expect(packageTargets.subtracting(projectTargets) == Self.packageOnlyTargets)
        #expect(projectTargets.subtracting(packageTargets) == Self.projectOnlyTargets)
    }

    /// CI はテストターゲットごとに `--filter '^<ターゲット>\.'` で別のプロセスに分けて回す
    /// （TASK-948.3）。新しいテストターゲットを足して ci.yml に書き忘れると、そのテストは
    /// CI で 1 件も走らないまま緑になる。Xcode のスキームの test.targets も同じ。
    @Test("どのテストターゲットも CI の 2 つのジョブと Xcode のスキームで回る")
    func everyTestTargetRunsInCIAndTheScheme() throws {
        let testTargets = try Self.packageTargetNames(calls: [".testTarget("])
        #expect(testTargets.contains("befoldTests"))
        let workflow = try String(
            contentsOf: Self.appDirectory().deletingLastPathComponent()
                .appendingPathComponent(".github/workflows/ci.yml"),
            encoding: .utf8
        )
        // 途中で終わったテストを失敗にするのは test-watchdog.sh なので、通さない行を作らない。
        let unguarded = workflow.components(separatedBy: "\n")
            .filter { $0.contains("--filter '^") && !$0.contains("scripts/test-watchdog.sh ") }
        #expect(unguarded.isEmpty, "test-watchdog.sh を通さずにテストを回している: \(unguarded)")
        let project = try Self.lines(of: "project.yml")
        for target in testTargets {
            // build-and-test と thread-sanitizer の 2 か所。
            let filter = "--filter '^\(target)\\.'"
            #expect(workflow.components(separatedBy: filter).count - 1 == 2, "ci.yml に \(filter) が 2 か所無い")
            #expect(project.contains("        - \(target)"), "project.yml のスキームの test.targets に \(target) が無い")
        }
    }
}
