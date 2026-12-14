import Testing

/// ターゲットの依存と外部パッケージの指定が、Package.swift（swift test 経路）と
/// project.yml（xcodebuild 経路）で食い違わないことを見る（TASK-954）。
///
/// 宣言を 1 か所にまとめる案（project.yml がローカルの Package.swift を読む形）は試作で退けた。
/// 本体 befold は SPM では実行ファイルのターゲットなので Xcode 側で組むしかなく、その直接の依存と
/// Sparkle の指定は project.yml に残る。そのうえ product を静的にリンクすると、BefoldKit のコードと
/// リソースが本体と QuickLook の appex の両方に入り、.app が 26 MB から 35 MB に増えた。
/// 動的な product はリンクの順序で組めなかった。そこで 2 か所の宣言は残し、ずれをここで落とす。
@Suite
struct PackageProjectDependencyParityTests {
    /// project.yml には書かず、Xcode ではテストホスト（befold.app）経由で解決している依存。
    /// GitLibrary のテストが libgit2 の C API と C シムを直接叩くため、swift test 側では明示が要る。
    private static let packageOnlyDependencies: [String: Set<String>] = [
        "befoldTests": ["target:CGitShim", "libgit2/libgit2"],
    ]

    /// swift test 経路でしか使わない道具（SwiftLint のビルドプラグインと SwiftFormat のコマンドプラグイン）。
    private static let packageOnlyPins: Set<String> = [
        "https://github.com/SimplyDanny/SwiftLintPlugins",
        "https://github.com/nicklockwood/SwiftFormat",
    ]

    @Test("各ターゲットの依存が Package.swift と project.yml で一致する")
    func targetDependenciesMatch() throws {
        let package = try BuildManifests.packageDependencies()
        let project = try BuildManifests.projectDependencies()

        // 読み取りが壊れていないことの下限チェック（空同士の一致で通さない）。
        #expect(package["befold"]?.contains("Sparkle/Sparkle") == true)
        #expect(project["befold"]?.contains("libgit2/libgit2") == true)
        #expect(project["BefoldCLI"]?.contains("swift-argument-parser/ArgumentParser") == true)

        for (target, dependencies) in package {
            guard let projectDependencies = project[target] else { continue } // ターゲットの有無は別のテストが見る
            let expected = dependencies.subtracting(Self.packageOnlyDependencies[target] ?? [])
            #expect(
                projectDependencies == expected,
                """
                \(target) の依存がずれている。Package.swift だけ: \(expected.subtracting(projectDependencies).sorted()) \
                project.yml だけ: \(projectDependencies.subtracting(expected).sorted())
                """
            )
        }
    }

    @Test("外部パッケージの版の指定が Package.swift と project.yml で一致する")
    func externalPackagePinsMatch() throws {
        let package = try BuildManifests.packagePins()
        let project = try BuildManifests.projectPins()

        // 読み取りが壊れていないことの下限チェック。
        #expect(package["https://github.com/ibrahimcetin/libgit2.git"]?.hasPrefix("exact ") == true)
        #expect(project["https://github.com/sparkle-project/Sparkle"]?.hasPrefix("from ") == true)

        var expected = package
        for url in Self.packageOnlyPins {
            expected.removeValue(forKey: url)
        }
        #expect(project == expected)
    }
}
