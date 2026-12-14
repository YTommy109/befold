// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "befold",
    defaultLocalization: "en",
    platforms: [.macOS("14.2")],
    // 外部パッケージの版の指定とターゲットの依存は project.yml にも同じものを書く。ずれると
    // PackageProjectDependencyParityTests が落ちる（TASK-954）。
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        .package(url: "https://github.com/SimplyDanny/SwiftLintPlugins", from: "0.58.0"),
        .package(url: "https://github.com/nicklockwood/SwiftFormat", from: "0.55.0"),
        // libgit2 の C ソースを SPM の C ターゲットとしてビルドするパッケージ。
        // プリビルドの XCFramework ではないため cmake を必要としない。
        // exact 指定にするのは、libgit2 の API/ABI ではなくリポジトリ形式の対応範囲
        // （extensions の許容一覧）が版で変わり、開けるリポジトリの集合が動くため。
        .package(url: "https://github.com/ibrahimcetin/libgit2.git", exact: "1.9.2"),
    ],
    targets: [
        // git_libgit2_opts（C 可変長引数）を Swift から呼ぶための薄い C シム。
        // 詳細は CGitShim/include/CGitShim.h の doc を参照。
        .target(
            name: "CGitShim",
            dependencies: [.product(name: "libgit2", package: "libgit2")],
            path: "CGitShim"
        ),
        .target(
            name: "BefoldCLI",
            dependencies: [
                // viewer のリソースと JS ブリッジを持つ BefoldKit ではなく、核の BefoldCore に依存する(TASK-955)。
                "BefoldCore",
                "BefoldPDFProbe",
                // コマンド定義(BefoldCLICommand / OpenCLIOptions)がここにあるため、
                // ArgumentParser は framework 側の依存になる。本体アプリ(befold)と
                // QuickLook 拡張は BefoldCLI に依存しないので、ArgumentParser は載らない
                // (本体と共有する型は BefoldCore にある。TASK-698)。
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "BefoldCLI",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // PDF の解釈(PDFDocument の生成)だけを持つ最小のターゲット。
        // BefoldKit を Foundation だけで成立する層に保つため、PDFKit を要する判定を
        // ここへ隔離する(TASK-598)。befold / BefoldCLI / BefoldRenderKit の 3 つが
        // ViewerLoadPipeline.load へ probe を渡す必要があり、その 3 つ全部から見える
        // 層は BefoldKit の隣にしか作れない(BefoldRenderKit へ置くと WebKit が CLI に
        // 入り、BefoldCLI へ置くと ArgumentParser が appex に入る)。
        // BefoldKit には依存しない——判定は `(Data) -> Bool` で完結する。
        .target(
            name: "BefoldPDFProbe",
            path: "BefoldPDFProbe",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // CLI と 3 つのホストが共有する核(FileType・ViewerLoadPipeline・CLI のワイヤ型・設定キーなど)。
        // viewer のリソースと JS ブリッジは持たない。BefoldKit が @_exported import で再公開するので、
        // 本体・BefoldRenderKit・QuickLook 拡張は BefoldKit を import するだけで使える。
        // CLI だけはこちらに直接依存し、BefoldKit にリンクしない(TASK-955)。
        .target(
            name: "BefoldCore",
            path: "BefoldCore",
            resources: [
                // 法令標準XML(e-Gov 法令検索)用の内蔵スタイルシート。文書側に
                // XSLT が付いてこないため befold が供給する(TASK-597)。--check も
                // ViewerLoadPipeline の全量読み込みの判定でこれを解決するため、核に置く。
                .copy("Resources/japanese-law.xsl"),
            ],
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        .target(
            name: "BefoldKit",
            dependencies: ["BefoldCore"],
            path: "BefoldKit",
            resources: [
                .process("Resources/Localizable.xcstrings"),
                .copy("Resources/viewer.html"),
                // viewer-src/ から esbuild で生成し、成果物もコミットしているバンドル
                // （生成手順は viewer-src/README.md）。ビルド時に Node を要求しないため、
                // ここでは通常のリソースとして扱う。
                .copy("Resources/viewer-bundle.js"),
                .copy("Resources/style.css"),
                // npm 依存から node_modules をコピーした生成物
                // （scripts/copy-viewer-vendor.mjs）。mermaid だけは遅延ロードのため
                // バンドルへ取り込まず、ファイルのまま同梱する。
                .copy("Resources/mermaid.min.js"),
                .copy("Resources/github.css"),
                .copy("Resources/github-dark.css"),
                .copy("Resources/github-markdown.css"),
                .copy("Resources/THIRD_PARTY_LICENSES.md"),
            ],
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        .target(
            name: "BefoldRenderKit",
            dependencies: ["BefoldCore", "BefoldKit", "BefoldPDFProbe"],
            path: "BefoldRenderKit",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        .executableTarget(
            name: "befold",
            dependencies: [
                "BefoldCore",
                "BefoldKit",
                "BefoldPDFProbe",
                "BefoldRenderKit",
                // git 連携は本体アプリだけが使う。QuickLook 拡張(appex)と CLI へは
                // 依存を入れない(appex に libgit2 がコンパイルされない構造にしておく)。
                "CGitShim",
                .product(name: "libgit2", package: "libgit2"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "befold",
            exclude: ["Info.plist", "befold.entitlements"],
            resources: [
                .process("Resources/Localizable.xcstrings"),
                .copy("Resources/befold-review-skill.md"),
                .copy("Resources/AppIcon.icns"),
                .copy("Resources/AboutOGP.png"),
            ],
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // **薄い入口だけを置く。** CLI ロジックは BefoldCLI にある(TASK-456)。
        // 実行ファイルターゲットの中身は Xcode のテストホストにできないため、
        // ここへロジックを戻すと befoldCLITests が xcodebuild test から外れる。
        .executableTarget(
            name: "befold-cli",
            dependencies: ["BefoldCLI"],
            path: "befold-cli",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // テスト用の共有ヘルパー。すべてのテストターゲットから使うため独立したターゲットに置く。
        // GUI 本体(befold)や BefoldRenderKit への依存を持ち込まないよう、依存は Foundation・
        // Testing(swift-testing。待機ヘルパーが Issue.record / SourceLocation / TimeLimitTrait を
        // 使う)・BefoldCore(プラットフォーム非依存。FileReading の fake が要る)に限ること。
        // SPM の通常ターゲットは befold(実行ファイル)に依存できないので、befold を要る補助は
        // ここに置けない(TASK-948.3)。
        // Testing はテストホスト外では解決できないため、リンクするのはテストターゲットに限る。
        .target(
            name: "BefoldTestSupport",
            dependencies: ["BefoldCore"],
            path: "BefoldTestSupport",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        .testTarget(
            name: "befoldTests",
            dependencies: [
                "befold", "BefoldCore", "BefoldKit", "BefoldPDFProbe", "BefoldCLI", "BefoldRenderKit",
                "BefoldTestSupport",
                // GitLibrary のテストが libgit2 の C API と C シムを直接叩く
                // (検索パスの往復・config 読み出しの検証)。
                "CGitShim",
                .product(name: "libgit2", package: "libgit2"),
            ],
            path: "befoldTests",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // 実 WKWebView のロードを走らせるテスト(TASK-948.3)。befold に依存させないので、
        // PDFView(befold の ZoomingPDFView)をこのターゲットからは作れない。PDFView の Vision 解析が
        // libdispatch のワーカーを使い切ると同じプロセスの WebView のロードが止まる(TASK-907)ため、
        // CI では befoldPDFTests と別のプロセスで回す。
        .testTarget(
            name: "befoldWebKitTests",
            dependencies: ["BefoldCore", "BefoldKit", "BefoldRenderKit", "BefoldTestSupport"],
            path: "befoldWebKitTests",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        // 実 PDFView を作るテスト(TASK-948.3)。CI では単体・WebKit と別のプロセスで回す(TASK-907)。
        .testTarget(
            name: "befoldPDFTests",
            dependencies: [
                "befold", "BefoldCore", "BefoldKit", "BefoldPDFProbe", "BefoldRenderKit", "BefoldTestSupport",
            ],
            path: "befoldPDFTests",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
        .testTarget(
            name: "befoldCLITests",
            dependencies: ["BefoldCLI", "BefoldCore", "BefoldPDFProbe", "BefoldTestSupport"],
            path: "befoldCLITests",
            plugins: [
                .plugin(name: "SwiftLintBuildToolPlugin", package: "SwiftLintPlugins"),
            ]
        ),
    ]
)
