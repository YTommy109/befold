# befold — macOS ネイティブアプリ 設計ドキュメント

## 概要

befold は macOS 向けの Mermaid ダイアグラム・ビューアアプリである。

- `.mmd` / `.md` を中心に、SVG / HTML / CSV・TSV / 画像 / PDF / 各種ソースコードをプレビュー表示する
- ファイル変更を監視し、`WKWebView` 上のレンダリング結果をプロセス内でリアルタイム更新する
- HTTP サーバーやポート管理を持たない、プロセス内完結の構成
- 同じ描画エンジンを Finder の QuickLook 拡張でも共有する

本文書はアプリ全体の総覧・索引を担う。サブシステム別の詳細は次を参照:

- [ファイル種別ごとの表示仕様](./file-type-display.md) — 種別ごとの扱い・変換・表示幅
- [ビューアの操作 UI](./viewer-ui.md) — ズーム・検索・文書内ジャンプ・表示モード・サイドバー
- [ビューア描画データフロー](./viewer-rendering-dataflow.md) — ファイル種別ごとの描画差異と、監視 → Store → WebView → JS の一気通貫
- [テキスト読み込みデータフロー](./text-loading-dataflow.md) — Swift 側の読み込み（チャンク分割・エンコーディング・サイズ制限）
- [QuickLook 拡張の仕様と実現方法](./quicklook.md) — appex 構成・サンドボックス制約・描画エンジン共有
- [CLI 起動経路とワイヤプロトコル](./cli-launch.md) — `befold` コマンドから本体アプリへの起動・転送

---

## アーキテクチャ

```text
befold.app (Swift 6 / AppKit + SwiftUI, macOS 14.2+)
  ├── AppDelegate                # ライフサイクルと @objc アクションの受け口（配線のみ）
  │     ├── AppStores                # アプリ全体で共有するストア・表示設定の束
  │     ├── ViewerWindowManager      # ウィンドウ生成・管理（開いている窓の一覧）
  │     │     ├── ViewerWindowSessionSync    # 開閉・rename・キー化に伴うセッション/履歴/ブックマークの追随
  │     │     ├── GlobalDisplayBroadcaster   # アプリの好み（ブックマーク・フォント）を全ウィンドウへ配る
  │     │     ├── DocumentlessWindows        # 文書を持たない窓（空タブ・⌘N の窓・フォルダー窓）を開く口
  │     │     └── RecentRepositoryRecorder   # 「最近使ったリポジトリ」の記録とタブ構成の更新
  │     ├── SessionRestorer          # 前回セッションのウィンドウ/タブ構成の保存・復元
  │     ├── DocumentOpener           # URL をビューアで開く唯一の入口（逐次化・ディレクトリ判定・選択パネル）
  │     ├── MainMenuCoordinator      # メインメニュー構築と動的メニューへのデータ供給
  │     ├── QuickOpenCoordinator     # Quick Open パネルの保持と候補源の組み立て
  │     ├── AppCLIRequestReceiver    # 別プロセスの CLI 要求の受信・ACK・重複排除
  │     ├── CLIShimCoordinator       # CLI シムの陳腐化チェックと設置
  │     └── AppUpdaterController     # Sparkle アップデータの保持と起動
  ├── FileWatcher                # DispatchSource によるファイル監視（0.2s デバウンス）
  ├── DocumentSource             # 文書の読み込みと監視（要求中の URL・削除検知）
  ├── ViewerStore                # @Observable 提示状態（表示モード・差分・倍率・行番号）
  ├── ViewerContentState         # 読み込みが確定させた表示状態（content / fileType / rejectReason / isTruncated）
  ├── ViewerWebView               # WKWebView（NSViewRepresentable、ViewerRenderer を保持）
  └── Sparkle 2                   # 自動アップデート（appcast フィード経由）

BefoldQuickLook.appex (QuickLook 拡張)
  └── PreviewViewController        # ViewerRenderer を直接使い 1 回描画（詳細は quicklook.md）
```

描画エンジン `ViewerRenderer`（+ `viewer.html`）は `BefoldRenderKit` に切り出し、
本体アプリの `ViewerWebView` と QuickLook 拡張の双方から共有する。
コアロジックとレンダリングアセットは `BefoldKit` に置き、各ターゲットから参照する。
そのうち CLI も使う核（`FileType`・`ViewerLoadPipeline`・CLI のワイヤ型・設定キーなど）は
`BefoldCore` に分けてあり、`BefoldKit` が `@_exported import` で再公開する。本体・QuickLook 拡張・
`BefoldRenderKit` は `import BefoldKit` だけで両方を使う。CLI がリンクするのは、viewer のリソースと
JS ブリッジを持たない `BefoldCore` だけである（TASK-955）。

ファイル変更は `FileWatcher → DocumentSource → evaluateJavaScript` という
同一プロセス内の伝搬で反映する（詳細は
[ビューア描画データフロー](./viewer-rendering-dataflow.md#監視--store--webview--js-の一気通貫)）。

### 本体は `BefoldCLI` / ArgumentParser に依存しない

依存は `befold-cli → BefoldCLI → BefoldCore` の一方向で、本体（`befold`）と
`BefoldRenderKit` は `BefoldCLI` も ArgumentParser も import しない。本体と CLI が
共有する型（`CLIOpenOptions` / `CLISortOrderOption` / `CLIRequest` / `CLIRequestWire` /
`AppBundle` / `AppVersion`）は `BefoldCore` に置く。ArgumentParser への適合
（`CLISortOrderOption` の `ExpressibleByArgument`）は `BefoldCLI` 側の extension に残す。
`CLIInstaller` は `NSAppleScript` を使う本体メニューの実体なので本体側にある。

破れないよう `scripts/check-app-no-cli-dependency.sh` が、`befold` と `BefoldRenderKit` の
import と、`BefoldApp/Package.swift` の `befold` ターゲットを検査する（pre-commit と CI の両方）。
`BefoldApp/project.yml` の依存は Package.swift と一致することを
`PackageProjectDependencyParityTests` が見るので、こちらでは見ない（TASK-954）。
`befold-cli` の推移的な依存に `BefoldKit` が無いことは `CLIDependencyIsolationTests` が見る（TASK-955）。

### `BefoldKit` はプラットフォーム非依存に保つ

`BefoldKit` と `BefoldCore` は本体アプリ・QuickLook 拡張・CLI が共有するコアロジック層で（CLI が使うのは `BefoldCore` だけ）、
**AppKit / SwiftUI / WebKit を import しない**。UI フレームワークが要る処理は
`BefoldRenderKit` か `befold` へ置く。依存は 1 つ入るたびに外すコストが上がるため、
「気をつける」ではなく import の一覧そのものを固定する。
`BefoldCore` も同じ検査を受ける（`scripts/check-befoldkit-platform-free.sh`）。

前例は `OpenDisposition`（TASK-594）。修飾キーと「開き方」の対応表そのものは
`BefoldKit/OpenDisposition.swift` の `OpenDisposition(commandKey:shiftKey:)` に閉じたまま、
`NSEvent.ModifierFlags` からの変換だけを `BefoldRenderKit/OpenDisposition+NSEvent.swift` の
`OpenDisposition(modifiers:)` が担う。判定規則を 2 箇所に分けずに、依存だけを上の層へ寄せる形。
置き場が `BefoldRenderKit` なのは、呼び出し元が同ターゲットの `DirectHTMLLinkPolicy` と
上位の `befold` の `FileListView` の両方にあり、依存が
`befold → BefoldRenderKit → BefoldKit` の一方向なので両方から見える最下層がそこになるため。

破れないよう `scripts/check-befoldkit-platform-free.sh` が担保する（`scripts/checks.sh` から
pre-commit と CI の両方で走る。pre-commit は `scripts/setup-git-hooks.sh` を実行したクローンにしか
入らないので、CI 側が本命）。判定は **許可するモジュールの列挙**（allowlist）で行う。「AppKit が無いこと」を
見る denylist だと、名前を挙げていない `Carbon` や `CoreGraphics` が素通りするため。
`import class AppKit.NSEvent` のような修飾つき import も拾う（型 1 つだけ借りる形で
依存が静かに戻る経路を塞ぐ）。

2 つ目の前例は `PDFDataProbe`（TASK-598）。こちらは変換ではなく**判定**なので、
専用のターゲット `BefoldPDFProbe` へ隔離し、`BefoldKit` へは
`ViewerLoadPipeline.PDFReadabilityProbe`（`@Sendable (Data) -> Bool`）として注入する。
`OpenDisposition` と違って `BefoldRenderKit` に置けないのは、`ViewerLoadPipeline.load` の
呼び出し元が `befold` / `BefoldCLI` / `BefoldRenderKit` の 3 つに分かれており、
`BefoldRenderKit` へ置くと WebKit が CLI に入り、`BefoldCLI` へ置くと ArgumentParser が
appex に入るため。3 つ全部から見える層は `BefoldKit` の隣にしか作れない。

**この probe には既定値が無い。** `BefoldKit` から実装を参照できないので、
デフォルト引数は方針ではなく**構造上置けない**。渡し忘れは必ずコンパイルエラーになり、
ホストごとに PDF の可否判定が食い違う経路が生まれない。

現時点の許可一覧は `Foundation` / `CryptoKit` の 2 つだけ。

### MainActor の外へ逃がす処理は `withBlockingWork` を通す

git サブプロセスの起動・`stat`・ディレクトリ列挙・ファイル読み込みのように
**同期的に長く塞ぐ**処理は、MainActor の外で実行する。その逃がし先は
`BefoldKit/BlockingWork.swift` の `withBlockingWork` に一本化してあり、
呼び出しごとに専用スレッドを立てて実行する。

`Task.detached` は使わない。Swift 並行の協調スレッドプールの上で走るため、
プール幅（= コア数）ぶんが同時に塞がるとプロセス全体の前進が止まる。症状は
「全スイート pass なのに `«unknown»` issue で run が exit 1」という、
失敗テスト名の出ない形で現れる（TASK-424 / TASK-427 / TASK-516 で 3 度再発した）。

破れないよう次の 3 つで担保する。

- `scripts/check-no-detached-blocking.sh`（pre-commit と CI）が
  Swift コード中の `Task.detached` を機械的に弾く
- CI の build-and-test が通常ランと並列の strict レッグで
  `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1`（プール幅 1）でも全件を回す。1 本でも協調スレッドを塞げば決定的に落ちる
- テストのフェイクが「遅い実装」を演じる同期ゲート `BlockingGate`
  （`BefoldTestSupport/BlockingWait.swift`）は、閉じたゲートをメインスレッドか
  Swift Concurrency のタスクの上で待とうとすると、塞がずに失敗を記録して戻る。
  フェイクを呼ぶ本番コードが `withBlockingWork` を通さなくなる退行は、
  どのレッグでも待たずにテスト名つきで落ちる

`BlockingGate` の待機は壁時計の上限を持たない。ゲートを開けるのはテスト本体で、
そこへ着くまでの時間は MainActor の順番待ちで決まるため、上限があると混雑のたびに
正しいテストが落ちる（TASK-619 / TASK-665 / TASK-672 で 3 度起きた）。戻らない回帰の
打ち切りはスイートの `.timeLimit` に委ねる。決定の経緯は
[ADR 0012](../adr/0012-sync-gate-without-wall-clock-bound.md) にある。
async の注入点がある箇所では、スレッドを塞がない `AsyncGate` を先に選ぶ。

---

## モジュール構成

```text
BefoldApp/
├── project.yml                # XcodeGen 定義（全ターゲットの単一定義元）
├── Package.swift               # SPM ビルド用
├── viewer-src/                 # viewer 用 TypeScript のモジュールソース（ESM）。
│                               # index.ts をエントリに esbuild で
│                               # BefoldKit/Resources/viewer-bundle.js を生成する
│                               # （型検査は npm run typecheck:viewer が別途担当）
├── viewer-test/                # viewer-src の Jest テスト（TypeScript）。Swift ターゲットの
│                               # 外に置くため SPM / XcodeGen の除外指定が要らない（TASK-623）。
│                               # 型検査は viewer-test/tsconfig.json（本体を extends）で
│                               # npm run typecheck:viewer-test が担当
├── BefoldCore/                 # CLI と 3 つのホストが共有する核（com.degino.befold.core）。
│   │                           # BefoldKit が再公開する。CLI はここにだけリンクする（TASK-955）
│   ├── ViewerLoadPipeline.swift / LoadHost.swift  # 読込可否・種別分岐 / ホスト別の上限の表
│   ├── FileReading.swift / StringChunkReader.swift / ChunkBoundary.swift  # 読込抽象化・チャンク読み・種別ごとの区切り方
│   ├── FileType.swift              # 拡張子→種別マッピングとレンダリング可否判定
│   ├── XSLStylesheetResolver.swift # XML に添えられた .xsl の探索と読み出し（XSLT 表示）
│   ├── JapaneseLawStylesheet.swift # 法令標準XML の判定と内蔵 XSL の供給
│   ├── CLIRequest.swift / CLIRequestWire.swift / CLIOpenOptions.swift  # CLI → 本体の要求とワイヤ表現
│   ├── KeyValueStorage.swift / SettingKey.swift / SettingKeys.swift  # 設定の置き場の
│   │                               # プロトコルと、型付きのキー定義（ADR 0014）
│   ├── SettingsMigration.swift     # 保存済みの設定を版数付きの表で 1 度ずつ移行する
│   ├── PathKeyedEntry.swift        # ファイルごとの値 1 件（並びに意味を持たせ、配列で保存する）
│   ├── WindowDefault.swift         # 窓ごとのライブ値に対する保存値（出発点と書き込み専用の記録口）
│   ├── BundleAccessor.swift        # `Bundle.befoldCoreResources`（japanese-law.xsl の置き場）
│   └── Resources/                  # japanese-law.xsl（--check の判定にも要るため核に置く）
├── BefoldKit/                  # レンダリングアセットと JS ブリッジ（com.degino.befold.kit）
│   ├── BefoldCoreExport.swift      # `@_exported import BefoldCore`
│   ├── RejectReason+Localized.swift # 拒否理由の表示文言（Localizable.xcstrings はここにある）
│   ├── ViewerXSLTBridge.swift      # XSLT 表示の Swift → JS 契約（type トークン・payload）
│   ├── ViewerBridge.swift          # Swift → JS（関数名・注入スクリプトの組み立て）
│   ├── ViewerBridgeMessage.swift   # JS → Swift（メッセージ名・ペイロードキーの契約）
│   │                               # （`referenceContextMenu` 等のブリッジメッセージ名はここ）
│   ├── ViewerDiffLayout.swift      # git 差分表示のレイアウト（inline / side-by-side）
│   ├── ViewerRenderOptions.swift   # render() に毎回添える表示オプションのスナップショット
│   ├── OpenDisposition.swift       # 修飾キー→「開き方」(現在タブ/新規タブ/新規ウィンドウ)の対応表。
│   │                               # JS ブリッジ経由のクリック・直接 HTML モードの
│   │                               # decidePolicyFor・サイドバーの行クリック / ⌘Return が
│   │                               # 共通で通る単一の解釈元
│   ├── RendererFeatures.swift      # 本体 / QuickLook の機能プリセット
│   ├── BundleAccessor.swift        # `Bundle.befoldKitResources`。SPM ビルドは
│   │                               # `.module`、Xcode ビルド（framework）は
│   │                               # `Bundle(for:)` を返し、両ビルドで Resources/ の
│   │                               # 解決先を一本化する
│   └── Resources/                  # viewer.html / viewer-bundle.js（viewer-src/ から
│                                    # esbuild でビルドした成果物。コミット済み）/
│                                    # mermaid / markdown-it / highlight.js / DOMPurify 等
├── BefoldPDFProbe/             # PDF の解釈（PDFDocument の生成）だけを持つ最小の層。
│   └── PDFDataProbe.swift      # PDFKit を要する判定を BefoldKit から隔離する（TASK-598）
├── BefoldRenderKit/            # 描画エンジン（本体 / QuickLook で共有）
│   ├── ViewerRenderer.swift + ViewerRenderer+*.swift    # WKWebView ドライバ
│   └── RemoteLoadBlocker.swift # WKContentRuleList でリモート読み込みを遮断
├── befold/                     # 本体アプリ（com.degino.befold）
│   ├── App/                    # ライフサイクル・ウィンドウ管理・メニュー・各種永続化ストア
│   ├── Viewer/                 # ビューア本体（ViewerWebView・サイドバー・検索・ナビゲーション）
│   ├── FileWatching/           # FileWatcher, FolderMonitor, FolderEventFilter, Debouncer, FileFingerprint, FileIdentity
│   ├── Updates/                # UpdateChannel（Sparkle の appcast フィード切替）
│   └── Resources/               # AppIcon.icns, Localizable.xcstrings
├── BefoldQuickLook/            # QuickLook 拡張（app-extension、com.degino.befold.quicklook）
├── BefoldCLI/                  # CLI 本体（コマンド定義・起動・要求転送・ワイヤ表現）
├── befold-cli/                 # CLI 実行ファイル（befold コマンド。Contents/MacOS/befold-cli）
│                               # 中身は BefoldCLIEntryPoint を呼ぶだけの薄い入口
├── BefoldTestSupport/          # テスト共有ヘルパー（依存は Foundation・Testing・BefoldCore）
├── befoldTests/                # 本体・BefoldCore・BefoldKit・BefoldRenderKit の単体テスト（Swift Testing）
│                               # （機能プリセット・バッジもここ）
├── befoldWebKitTests/          # 実 WKWebView にロードさせるテスト（QuickLook 1 回描画もここ）
│                               # befold に依存しないので PDFView は作れない
├── befoldPDFTests/             # 実 PDFView を作るテスト（CI は各ターゲットを別プロセスで回す）
└── befoldCLITests/             # CLI の Swift Testing テスト
                                # （QuickLook 関連は拡張の Info.plist 検証のみ）
```

---

## App/ の主要コンポーネント

| コンポーネント | 責務 |
|---|---|
| `AppDelegate` | アプリライフサイクルの起点と、メニュー/レスポンダチェーンから呼ばれる `@objc` アクションの受け口。依存の合成と各コーディネータへの転送だけを行い、実装は持たない |
| `AppStores` | アプリ全体で 1 個ずつ持つ永続化ストアと表示設定の束。束ねた 1 個を配ることで「全体で共有」を構造として保つ。設定の置き場（`KeyValueStorage`。本番は `AppDelegate` が渡す `UserDefaults.standard`）を受け取り、全ストアへ配る |
| `SettingKeys`（BefoldCore の `SettingKeys.swift` とアプリの `SettingKeys+App.swift`） | 保存する設定の宣言（キー名・既定値・範囲・保存形式との変換）。ストアは `storage.value(_:)` / `storage.set(_:for:)` で読み書きし、未設定・型違い・知らない値はどれも既定値として読む。直の読み書きとキー名の重複は `scripts/check-setting-keys.sh` が落とす（ADR 0014） |
| `SettingsMigration`（BefoldCore） | 保存済みの設定を今の形へ写す移行の表。段の並びの添字 + 1 が版数で、済んだ版を `SettingsSchemaVersion` に記録し、それより後の段だけを 1 度ずつ実行する。版 1 は永続化をやめた表示状態の廃止キー 7 本の削除、版 2 はブックマークの移行、版 3 はズーム倍率の旧辞書 `ViewerZoomLevels` を `ViewerZoomHistory` へ写す移行（旧形式に書いた時刻が無いのでパス順に並べる。TASK-945.5）。`AppStores` の生成時と、CLI が本体未起動のまま `--bookmark` でブックマークを書き込む前の 2 か所で、ストアを作る前に呼ぶ。新しい移行は末尾に段を足す（並べ替え・削除はしない）。ダウングレードは想定しない（TASK-945.4） |
| `WindowDefault` | 窓の設定の保存値 1 つ（ADR 0002「窓の状態」）。受け取るキーは窓の出発点の範囲のものだけで、保存値は生成時に 1 回読んで覚える。窓には `binding()` で窓ごとに作る出発点と、読み取りを持たない記録口（`WindowDefaultRecording`）だけを渡す。同じ値の記録は書き込まない。見出しジャンプ・サイドバー開閉・行番号はこの型をそのまま使い、サイドバー表示 4 値と窓の大きさはこの型を組み合わせる |
| `ActiveViewerProvider` | 「いま操作対象のビューアウィンドウ」を引く手続きの定義点（Quick Open パネル表示中も `NSApp.mainWindow` が元ウィンドウを指す前提をここだけに置く） |
| `DocumentOpener` | URL をビューアウィンドウで開く唯一の入口。逐次化・ディレクトリ判定（実 FS）・ファイル選択パネル。ディレクトリは中のファイルへ解決せず、その一覧を出す窓（`DocumentlessWindows.openFolder`）で開く（ADR 0013 決定 5） |
| `MainMenuCoordinator` | メインメニューの組み立てと、Recent / Bookmarks / 最近使ったリポジトリへのデータ供給（各 `NSMenuDelegate` の保持） |
| `QuickOpenCoordinator` | Quick Open パネルの保持、候補源（`AppQuickOpenEnvironment`）の組み立て、決定先を開く。候補の起点は手前の窓から `ViewerWindowOpenPolicy.originDirectory` が決めるフォルダー（文書の親、文書が無ければサイドバーの表示中フォルダー）で、⌘O のパネルの初期フォルダーも同じ値を使う（TASK-944.3）。git 索引はこのフォルダー自身が属するリポジトリで引く（`GitFileIndexing` の `forDirectoryAt:` 版） |
| `AppCLIRequestReceiver` | 別プロセスの CLI 起動から転送された要求の受信。ACK 返送と `requestID` 単位の重複排除。**生成と同時に購読するため `AppDelegate.init` で eager に作る** |
| `CLIShimCoordinator` | `/usr/local/bin/befold` の陳腐化チェックと設置、結果案内 |
| `ViewerWindowManager` | ビューアウィンドウの生成・破棄と、開いている窓の一覧の保持。一覧は文書の有無を問わず全ての窓を並べた配列 1 本で、パスを鍵にしない。どのファイルを出している窓かは窓の今の `fileURL` から引く（`controllers(showing:)`）ので、ファイル切替・リネームで一覧を書き換えない（TASK-947.1）。開閉に伴う記録の追随は持たず、`ViewerWindowSessionSync` へ委ねる |
| `ViewerWindowSessionSync` | close / rename / ファイル切替 / key イベントを受けての、セッション・最近使った項目・ブックマークの追随。「開いた」記録の入口は `noteOpened(_:in:)` の 1 つで、セッションは `isRestorable`、利用履歴は `recordsUsageHistory` で窓の種別から決める。スライド窓はセッションに書かず、「閉じた」判定（`noteClosedIfNoWindowRemains`）でも数に入れない（TASK-612）。`recordDocumentChange` は rename / 切替のどちらでも最後に `noteOpened(_:in:)` を通す（rename 固有の付け替えを先に済ませてから合流させる。TASK-616）。`ViewerWindowControllerDelegate` 準拠（窓の一覧の書き換えはマネージャの `register` / `detach` を通し、こちらが呼ぶのは閉じた窓の `detach` だけ。切替・リネームでは一覧を書き換えない / TASK-947.1。窓を作らない関心なのでマネージャから分離した） |
| `GlobalDisplayBroadcaster` | アプリ全体で 1 つの表示設定（ブックマーク・コードフォント・CSV の数値表示）を開いている全ウィンドウへ配る。窓ごとのライブ値と窓の状態（ADR 0002）は扱わず、`SidebarDisplayDefaults` も `ZoomStore` も型として持たない |
| `RecentRepositoryRecorder` | 「最近使ったリポジトリ」への記録。git ルート/ラベルの解決は detached タスクで行い、反映のみ MainActor へ戻す |
| `ViewerTabGrouping` | タブグループ規則（結合・タブ構成スナップショットの組み立て・Window メニューを選択中タブだけに揃える・Space からはぐれた窓の救出）。新しいタブ（`.newTab`）は**背面で開き、表示も焦点も起点に留める**（Safari の cmd+クリックと同じ。`present(select: false)` が表示後に起点タブへ選択を戻す）。セッション保存/復元と最近使ったリポジトリが同じ解釈を共有する単一の置き場。結合の置き場所は `NewTabPlacement`（同じファイルに置く）を**必須引数**で受け、`.end` はグループ末尾、`.afterSource` は起点タブの直後（同じ起点から続けて開いたときは直前の派生タブの直後で、クリック順に並ぶ。起点の `ViewerWindowController.lastSpawnedTab` が直前の派生タブを weak で覚え、同じグループに残っている間だけ使う）。開いた元が決める値で、サイドバー由来（`ViewerWindowController+FileList`）は `.end`、文書内リンク由来（`ViewerWindowController+References`）は `.afterSource` を `openFileElsewhere` クロージャで渡す（TASK-611。Safari がリンク由来のタブを現在のタブの隣に開くのと同じ考え方） |
| `ViewerDisplayOptionsApplier` | 既に開いているウィンドウへの CLI 表示オプション適用規則。新しい窓には呼ばない（生成時に当たっているので、呼ぶと 2 回当たる） |
| `CLIDisplayOverrides` | CLI のこの起動限りの上書き（表示モード・比較基準・行・並び順・不可視ファイル・変更ファイルのみ・行番号・開閉）を 1 つにまとめた値。開く要求ごとに `CLIOpenOptions` から 1 回作り、新しい窓は `ViewerWindowController.init`、既存の窓は `ViewerDisplayOptionsApplier` で 1 回だけ当てる。どの値もライブ値だけを変え、保存値は書かない |
| `ViewerWindowBuilder` | 新しい窓のコントローラの生成。初期表示状態（サイドバーの開閉・窓の寸法）を解決し、共有依存と差分の取得元（`GitDiffLoader`。全窓で 1 個）を渡す。`ViewerWindowManager` が init で 1 個だけ作って持つ。開いている窓の一覧への登録・delegate の配線・表示はマネージャ側に残す |
| `ViewerWindowDependencies` | 窓の生成経路（`ViewerWindowManager` → `ViewerWindowController`）を素通しする共有物（アプリ全体で 1 つの表示設定・ストア）の束。init に既定値を持たないことが「渡し忘れが静かに別インスタンスになる」を塞ぐ担保（TASK-319 / TASK-558） |
| `ViewerWindowOpenPolicy` | 窓を開くときの純粋な判定（disposition の解釈・要求を受ける文書の無い窓の判定・既存ウィンドウの再利用規則・サイドバー初期開閉の解決順）。副作用は持たず、候補も記憶も引数で受ける。再利用の判定は 2 段で、**種別の絞り込み（`acceptsReopen`）が disposition に関係なく先に掛かり**、そのあとに disposition ごとの規則が続く（TASK-613 / TASK-614）。記憶済みのリストから開くときに既存の窓を探す範囲（⌘N の窓なら同じタブグループ、ほかは全ての窓）は `ViewerWindowOpenPolicy.existingWindowScope` が決める（TASK-916 / TASK-963）。`effectiveDisposition(_:relativeTo:)` は起点の窓の種別を見て `.newTab` を解釈し直し、起点がタブへ合流しない種別（スライド窓）なら `.newWindow` へ倒す。**起点の種別で分岐するのはこの型だけ**で、`openViewer` は戻り値を同名のローカルで shadow して以降が元の要求へ触れないようにする（TASK-615） |
| `SessionRestorer` | 前回セッションのウィンドウ/タブ構成のスナップショット保存と復元 |
| `AppUpdaterController` | Sparkle アップデータの保持・起動と、チャンネル別 appcast フィード URL の供給（`SPUUpdaterDelegate` 準拠。詳細は「自動アップデート」節） |
| `DocumentController` | `NSDocumentController` のサブクラス。Recent Documents からのオープンを `AppDelegate` に委譲 |
| `MainMenuBuilder` | メインメニューをコードで構築。トップレベルは App / File / Edit / View / Bookmarks / Window / Help の 7 つで、ブックマークは追加・削除のトグルと一覧を 1 つのメニューに集約する（TASK-535）。一覧は `BookmarksMenuController` が表示直前に作り直すが、**固定部（トグルと「ブックマークを編集…」）は組み立て時にも `addBookmarksFixedItems(to:)` で置く**——`MenuShortcutCatalog.snapshot` は `NSApp.mainMenu` へ設定する前のメニュー木から取るため、delegate が作る項目は Help のショートカット一覧に載らない。「ブックマークを編集…」のキーは ⇧⌘D（TASK-620.4）。キーの文字は ⌘D のトグルと同じ `BookmarkShortcut.keyEquivalent` から取る。TASK-536.1 では Help の一覧と紹介サイトのショートカット検証に載る項目が増えるのを避けてキー等価を付けていなかったが、入口がメニューだけでは遠いので方針を改めた |
| `MenuShortcutCatalog` / `HelpShortcutSections` | Help > キーボードショートカット に並べる一覧の組み立て。メニュー由来は `NSMenu` から抽出し、メニューを経由しない操作は `ViewerShortcutCatalog` / `SidebarShortcutCatalog` / `QuickOpenShortcutCatalog` から引く。キー表記の組み立ては `ShortcutKey` に集約し、一覧と実装のずれは各カタログの突合テストで落とす。ビューア内の一覧はスクロールのキーに加え、文書内ジャンプの Enter / ⇧Return と、検索バー・ジャンプバーを閉じる Esc を載せる |
| `ButtonCommand` | メニュー項目と同じ操作をするボタンの一覧。メインメニューをアクションと tag で引き、ツールチップに添えるショートカットを作る（TASK-969） |
| `ShortcutHintModel` / `ShortcutHintPreference` | 押したボタンのショートカットを短く出す表示の状態（窓ごとに 1 個）と、そのオン・オフの設定（アプリ全体）。設定はボタンが押されるたびに置き場から読むので、窓へ配り直す経路を持たない（TASK-970） |
| `RecentDocumentsStore` / `RecentDocumentsMenuController` | 最近使ったファイルを UserDefaults に自前で永続化しメニュー描画（ad-hoc 署名では OS 標準の Recent Documents が更新のたびにリセットされるため） |
| `BookmarkStore` / `BookmarkLibrary`（BefoldCore） | ブックマークの永続化。値は `BookmarkLibrary`（エントリ = 正規化パス + 任意の別名 + 所属フォルダーの名前列、フォルダー = 名前列 + 展開状態）で、UserDefaults キー `Bookmarks` に JSON で 1 つ。純粋な操作（追加・削除・別名・rename 追随・フォルダーの作成/改名/削除/移動/展開状態）は値型 `BookmarkLibrary` にあり（同じ親の下でフォルダー名は一意、削除は配下を親へ繰り上げる、記録の無い所属はルート扱いで読む）、`BookmarkStore` は「読む → 1 操作 → 書く」の薄い層。**フォルダー（ディレクトリ）はブックマークできない**（ウィンドウ側のトグルがフォルダー一覧の表示中は無効なのと同じ仕様）。規則は `BookmarkStore.canBookmark` の 1 つで、パスを外から受け取る入口（Bookmark Editor へのドロップ・`befold --bookmark`）がこれで弾く。CLI は GUI へ転送する前に弾く（転送先はパスを判定しない）。以前の版で追加されたフォルダーのブックマークは消さずに表示し続ける（TASK-621）。`BookmarkEntry.url` は `URL(filePath:directoryHint:)` で作りファイルシステムを見ない（`URL(fileURLWithPath:)` は stat するため、表示・ソート・Quick Open の候補収集のたびにブックマーク先を見に行っていた。TASK-620.1）。デコード済みの値をメモリに持ち、自分の書き込みで更新する——前提は「同一プロセスの writer はこのインスタンスだけ」（`AppStores` が 1 個、CLI は GUI 起動中は転送）。**エントリの配列順が各フォルダー内の並び**（手動の並び）で、追加は末尾、並び替えは `move(_:to:before:)`（兄弟の直前、兄弟が行き先に居なければ末尾）、別名や rename 追随では位置を変えない。手動の並びを知らない版が書いた値は `hasManualOrder` を持たず（nil）、表示名順で見せていたので、`SettingsMigration` の版 2 の段で `orderedManually()`（表示名順へ安定ソートして印を付ける）を保存する。旧キー `BookmarkedPaths`（パス配列）からの変換も同じ移行の中で行い、旧キーは移行の有無にかかわらず削除する（TASK-536.1 / TASK-620.3）。移行は版数で 1 度だけ走るので、移行後に古い版のアプリが保存し直して印が落ちても並べ直さない（ダウングレードは想定しない。TASK-945.4）。GUI と CLI（`befold --bookmark`）が同じ実装を使う |
| `BookmarksMenuController` | Bookmarks メニューの一覧を表示直前に作り直す `NSMenuDelegate`。フォルダーはサブメニューとして再帰的に組み、各階層でフォルダーが先（名前順）・エントリが後（保存順 = Bookmark Editor での手動の並び。順序は `BookmarkLibrary.children(of:)` が決める）。表示名は `BookmarkEntry.displayName`（別名 ?? ファイル名）で並べ、右列のパスは別名を付けても親ディレクトリのまま。項目のアイコンは `BookmarkEntry.iconType`（拡張子だけから決まる `UTType`）の型アイコンで、パスからは引かない（`addFileItems` の `icons` は既定値の無い必須引数で、パスから引く Recent と呼び出し元ごとに選ぶ）。**`FileReading` を持たない**（存在確認は `MissingBookmarksPruner` に閉じる） |
| `HostedPanelPresenter` / `HostedPanelWindowController` | 単一インスタンスのパネル（About / 設定 / ブックマーク管理 / Help 配下）の生成と開閉トグル。`HostedPanel` の case ごとの中身・タイトル・サイズは `makeController` の 1 箇所に置く。パネルからファイルを開く経路は `openHandler`（`DocumentOpener.openViewer`）を既定値なしで受ける。開く位置は `HostedPanelPlacement`（既定値なしの必須引数）で決める：読むだけのパネル（About・Help 配下）は閉じていた窓を開くたびに中央（表示中の窓をメニューから前面化するときは動かさない。TASK-660）、ブックマーク管理と設定は `.remember` で NSWindow の frame autosave に最後の枠を覚える。リサイズ可能なブックマーク管理は位置とサイズが戻り、リサイズ不可の設定は AppKit が位置だけを戻してサイズは中身に従う（TASK-657 で実測）。パネルごとの方針は `HostedPanel.placement`（網羅的な switch）の 1 箇所。`.remember` は保存値が無い初回だけ中央に置く（TASK-656。表示前の init で置くので、表示時の判定は保存名の有無と表示中かどうかだけ）。保存名はパネルごとに一意で（テストで固定）、同じ名前の窓が生きていて登録を拒否されたら開発時に assert で止める（TASK-659） |
| `BookmarkManagerModel` / `BookmarkManagerView` | Bookmark Editor（Bookmarks > ブックマークを編集…）。モデルは `BookmarkStore` のスナップショット（`BookmarkLibrary`）を持ち、各操作はストアへ書いてから取り直す。ブックマークの**集合**が変わったとき（削除）だけ `onChange` → `refreshAllToolbars` で全窓へ伝え、別名・フォルダーの変更では呼ばない。Bookmark Editor が key になったときも取り直す（窓側の ⌘D で変わった分を拾う）。一覧はフォルダーの `DisclosureGroup` を再帰で組むツリーで、行の識別は `BookmarkRow`（フォルダー = 名前列 / ブックマーク = 正規化パス）。ブックマーク行は表示名の下に `BookmarkEntry.detailPath` を添える（別名が無ければ親ディレクトリ、別名があればファイル名まで含むパス。別名で表示名からファイル名が消えても何のファイルか分かるように。TASK-620.5）。別名の操作は「別名を設定…」と表示し、ファイル自体の改名と取り違えないようにする。行の操作（ブックマーク行: 別名・フォルダーへ移動・削除 / フォルダー行: 改名・新規フォルダー・削除）は右クリックと行の右端の ⋯（borderless の `Menu`）の 2 つの入口から開け、中身はどちらも同じ `@ViewBuilder`（`bookmarkActions` / `folderActions`）から作る（入口ごとに項目を書くと片方だけ項目が増える形で割れるため。TASK-620.2）。ダブルクリックで開く範囲は ⋯ を除いた行の本体だけ。行のアイコンはサイドバーと同じ種別のアイコンだが、サイドバーの `NSWorkspace.icon(forFile:)` ではなく `BookmarkEntry.iconType` から引く（拡張子の無い名前は汎用の書類アイコン。TASK-620.1）。**stat はしない**（欠落バッジを出さない）。文字入力（別名・フォルダー名）は 1 つの `.alert` + `TextField` を `BookmarkManagerPrompt` で使い回す（インライン編集は持たない）。フォルダーの削除は配下を親へ繰り上げるので確認を挟まず、名前の重複だけを alert で伝える。**Finder からの D&D** はアプリ内で唯一の `onDrop` 実装（`BookmarkDragTransfer`。ビューの `@State` に触れないので別の型にしてある）で、Bookmark Editor 全体（→ トップレベル）とフォルダー行（→ そのフォルダー）が `.fileURL` を受ける。受け入れ規則は `BookmarkManagerModel.dropDecision`（純粋関数）：登録済みは数えない / 存在しなければ弾く / フォルダーは弾く（`BookmarkStore.canBookmark`）/ 通常ファイルで対応形式でなければ弾く。存在確認はドロップの瞬間だけ `withBlockingWork` で行い、表示では stat しない約束を保つ。弾いた分はモーダルにせず Bookmark Editor の下部の 1 行で伝える。**Bookmark Editor 内の行 D&D**（TASK-620.3）はブックマーク行だけがドラッグ元（⋯ を除く行の本体に `.onDrag`）で、運ぶ型はアプリ内専用の `com.degino.befold.bookmark-entry`（`UTType.bookmarkEntry`。Info.plist の `UTExportedTypeDeclarations` に宣言しないと挿入線は出てもドロップが届かない。実測）。`.fileURL` は載せないので Finder からの追加の受け口と型で分かれる。行間へのドロップは各段のエントリの `ForEach` の `.onInsert` → その段の兄弟の直前へ、フォルダー行と Bookmark Editor 全体の `.onDrop` は内部型ならそのフォルダー（トップレベル）の末尾へ移し、`.fileURL` なら従来の追加。挿入先は兄弟の URL でドロップの瞬間に決め、非同期の取り出しを待つあいだの一覧の変化で index がずれないようにする。フォルダー行はドラッグできない（フォルダーは名前順のまま） |
| `SessionStore` | 終了時のウィンドウ/タブグループ構成（`SessionLayout`）の型。各グループ（＝窓 1 枚）は寸法（`frame`）も持ち、再起動時に窓ごとの大きさを戻す（ADR 0010「窓の状態」）。アクティブ記録の `noteActivated(_:kind:)` は**種別を必須引数で受け、ゲートをストア側に置く**——書き手が `ViewerWindowSessionSync.viewerWindowDidBecomeKey` と `AppDelegate.applicationShouldTerminate` の 2 つあり、呼び出し側の `if` では片方だけ落とせるため（TASK-616。`RecentDocumentsStore.noteOpened(_:kind:)` と同じ形）。復元時にキーにする窓を引く `ViewerWindowManager.window(forPath:)` も `isRestorable` な窓だけを見る |
| `WindowFrameStore` | **新しいウィンドウの出発点になる寸法**をアプリ全体で 1 個だけ永続化（`WindowFrameLastUserAdjusted`）。書く契機はリサイズの確定のみで、閉じたときには書かない（一括で閉じたときの到達順が AppKit 任せのため）。ファイル単位では持たない——URL を引数に取る API を置かないことで粒度を型で守る（ADR 0010 / TASK-583） |
| `ZoomStore` | ファイルごとのズーム倍率を永続化（0.5〜2.0、25% 刻み）。保存は 500 件までで、超えたら最後に倍率を変えた時刻が最も古いファイルから保存を消す（そのファイルは既定の倍率で開く）。読み取りでは並びを変えない（TASK-945.5） |
| `WindowPresentationMemory` | ファイルごとのスクロール位置（レンダリング/ソース別）・表示の側（レンダリング/ソース）・回転角（ファイル自身の向きに足した角度。最終角度ではない = #742）と、窓に 1 つの差分の有無（ファイルを切り替えても持ち越す = TASK-941）を、**その窓の生存期間だけ**記憶する。ファイル単位の値は `DocumentRecord` に置き、パスの表を持たない。`UserDefaults` を型の依存として持たず、永続化できない。生成するのは `ViewerDocumentPresenter` の 1 箇所だけで、窓ごとに 1 個（TASK-565）。表は「記憶の種類」で並び、面（web / PDF）では分けない——どの面がどれを使うかは能力（`canRotate` 等）が決める（TASK-574.3）。**記憶へ位置が届く経路は両面とも「切替直前の pull」1 本**。かつて web 面だけが持っていたスクロールごとの継続通知は、位置を永続化していた頃の名残なので撤去した（`PresentationMemoryWriteDirectionTests` が復活を検知する） |
| `WindowDocuments` / `DocumentRecord` | 窓がこれまでに提示した文書ごとの、**窓の生存期間だけ**の記録（スクロール位置・表示の側・回転）。表示の記憶・戻る/進む履歴（`HistoryEntry.file`）・⌘U の戻り先が文書をパスではなくこの参照で指すので、リネームでは `WindowDocuments.rename(from:to:)` が記録の URL を 1 回書き換えるだけで済む。一覧は配列で、パスを鍵にしない（TASK-947.2）。記録ごとの文書 ID（`documentID`）は描画へ渡り、WebView からの倍率の通知と描画の切替判定がこれで文書を引く。ID はリネームで変わらない（TASK-947.3）。窓ごとに 1 個で、`ViewerDocumentPresenter` が持ち、store で文書を開く口（`openDocument`）も同じ型にある |
| `SidebarDisplayDefaults` | サイドバー表示 4 値（表示形式・不可視ファイル・変更ファイルのみ・並び順）の**新規ウィンドウの初期値**をアプリ全体で永続化。ライブ値は窓ごと（ADR 0002「窓の状態」）で、4 値をキーごとの `WindowDefault` で持ち、窓は `binding()` の出発点とキーごとの記録口（`SidebarDisplayRecorder`。読み取りを持たない）を受け取る。記録するのは利用者が変えたキーだけで、CLI で上書きした値は保存されない |
| `AppStores.sidebarCollapseDefaults` | サイドバー開閉の保存値（`WindowDefault<Bool>`。キーは `SidebarLastToggledCollapsed`）。ADR 0002 の窓の状態で、アプリ全体に 1 つ。起点の窓が無い新規ウィンドウと再起動後の初期値にだけ使う。タブの初期値は起点の窓の現在値（`ViewerWindowOpenPolicy.initialSidebarCollapsed`）で、窓を開くだけでは書かない |
| `FindOptionsPreference` | 検索の3トグル（大文字小文字区別・単語一致・正規表現）をアプリ全体で永続化 |
| `NavigationHistory` | タブごとの戻る/進む履歴スタック（非永続）。エントリは文書をパスではなく `DocumentRecord` で指し、表示ディレクトリが文書の親なら「文書の親」として持つので、リネーム・移動で履歴を書き換えない。移動で隣り合うエントリが同じ表示になった段は、戻る/進むが飛ばす（TASK-947.2） |
| `SwipeHistoryNavigation` | トラックパッド水平スワイプから履歴移動方向を判定する純粋ロジック |
| `SidebarNavigator` | サイドバー選択・履歴からのファイル切替を仲介 |
| `CLIInstaller` | `/usr/local/bin/befold` に CLI 実行ファイルへの symlink を設置（詳細は [CLI 起動経路](./cli-launch.md#cliinstaller-が設置する-shim)） |
| `ViewerWindowController` | 1 ウィンドウ分のビューア制御（依存の保持と生成手順、および外から来る契機の受け口）。実処理は独立した協働オブジェクトへ出してある（下記）。手元に残る拡張は `+FileNavigation` 提示対象の移動と、提示開始の 2 つの契機（最初の文書の `beginInitialPresentation` とファイル切替の `performFileSwitch`） / `+MenuActions` メニュー・ツールバー由来の `@objc` アクションと validate / `+Capabilities` 能力導出の入力集め / `+SidebarHost`・`+Renderer`・`+WindowDelegate` 各プロトコル準拠 |
| `ViewerWindowAssembler` | ウィンドウ生成時の部品の組み立てと配線（分割ビュー・サイドバーナビゲータ・WebView コマンド・ストア購読・スワイプ監視）。工程の中身だけを持ち、順序制約は `ViewerWindowController.init` に残す。`openInitialDocument` は最初の文書を開くところまでで、提示を始める工程は持たない |
| `ViewerDocumentPresenter` | 文書の状態（表示モード・倍率・スクロール位置）の遷移と提示開始の 3 契機（ADR 0002 段 1）。cmd+U の戻り先の記憶（`SourceToggleReturn`）と、窓の生存期間だけの記憶（`WindowPresentationMemory` と文書の記録 `WindowDocuments`）の所有もここに閉じる |
| `SourceToggleReturn` | cmd+U で離れた直前のモードと文書の記録。戻り先として使えるか（同じ文書・反対側・いま選べるモード）の照合だけを持つ値型で、`ViewerDocumentPresenter` が窓ごとに 1 個持つ |
| `ViewerDiffPresenter` | git 差分の非同期取得・世代管理・レイアウト設定。取得を登録した契機で `ViewerDiffContent.pending` を立て、着地で確定させる（確定差分を表示中の取り直しでは降格しない） |
| `ViewerDiffContent` | 差分取得の結果状態（`unavailable` / `pending` / `diff(String)`）。「未着」と「確定して差分なし」を型で区別する。未確定の間、レンダラ（`ContentUpdatePlanner`）は描画済みの表示があれば再描画を見送って前の表示を残す。モード切替でもファイル切替でも、差分なしのソースが一瞬見える中間状態を作らない（TASK-407 / TASK-942）。本文が現在のファイルに着地するまでは、差分モードの状態を未確定として渡す（`DocumentSurfaceStack.rendererDiffState`） |
| `ViewerCapabilitiesFactory` | 提示状態から `ViewerCapabilities` を導出する純関数（ADR 0002 段 2）。どの入力を信じるかをここ 1 箇所に置く |
| `GitDiffAvailability` | 差分表示モードを選ばせてよいかを決める git 側の事実（可用性・そのファイルに差分として出せる変更があるか）。基準ディレクトリの種別と `SidebarGitStatus` から導く純粋な写像で、**確定した否定の事実（git 管理外／扱えないリポジトリ／変更なし・未追跡）でだけ選択不可にする**。未解決の間は選べるままにして初期表示での入れ替わりを 1 方向に限る。フォルダーが git 由来の機能を出してよいかの判定そのものは `BaseDirectoryDescriptor.allowsGitFeatures(_:)` にあり、サイドバーの「変更のあるファイルのみ」と共有する（TASK-537） |
| `ViewerReferenceRouter` | 本文中のリンク・パス参照を開き、参照先が見つからなければそれを知らせ、右クリックメニューを出す層。解決（`ReferenceResolutionCoordinator`）とメニュー（`ReferenceMenuPresenter`）を持ち、窓への操作は `ViewerReferenceRouterHost`（weak）越しに行う。解決役は外から触らせず、窓が要る操作（索引の先読み・右クリックメニュー）だけをこの型のメソッドとして出す。窓ごとに 1 個で `ViewerWindowController` が持つ（TASK-953 で窓の拡張から切り出した） |
| `ReferenceMenuPresenter` | 参照の右クリックメニューの項目定義・表示・実行（`@objc` アクションを含めて 1 型に閉じる） |
| `ViewerWindowChrome` | `NSWindow` そのものの生成・外観・タイトル追従・初期フレーム決定。窓を 1 枚しか知らず、文書の状態にも他の窓にも触れない（重なり判定は述語で受け取る） |
| `ViewerWindowKind` | ビューア窓の種別（`.viewer` / `.slide`）。生成時に決まり以後変わらない（`let` で受ける）。`allowsSidebar` / `hasToolbar` / `joinsTabs` / `isRestorable` / `recordsUsageHistory` / `acceptsReopen` の 6 つの述語と `defaultContentSize`（`.viewer` は 1100×850、`.slide` は 1280×720 = 16:9）を持ち、**呼び出し側で `kind == .slide` と書かない**。`.slide` はプレゼン用のスライド窓で、サイドバー無し・ツールバー無し・タブ合流なし・セッション復元の対象外・利用履歴に残さない・再オープンの受け皿にならない。`joinsTabs` は**両方向をこの 1 つで決める**——既存のグループへ合流する側（`ViewerWindowChrome` の `tabbingMode`）と、この窓のグループへ他の窓が加わる側（`ViewerWindowOpenPolicy.effectiveDisposition`）。器の `tabbingMode = .disallowed` は**自動**タブ化しか止めず、`NSWindow.addTabbedWindow(_:ordered:)` の明示的な結合は通る（TASK-615）。`recordsUsageHistory` は「最近使った項目」と「最近使ったリポジトリ」の両方を 1 つの述語で扱い、判定は各履歴ストア（`RecentDocumentsStore.noteOpened(_:kind:)` は `kind` を必須引数で受け、`RecentRepositoryRecorder.recordIfNeeded(for:controller:)` は解決を始める前に弾く）の中に置く（TASK-610） |
| `SlideKeyAction` / `SlideKeyMonitor` | スライド窓の前後移動キー。判定は keyCode の純粋な表（Space・↓ が次、Shift+Space・Backspace・↑ が前、⌘/⌥/⌃ 付きとテキスト入力中は素通し）で、検知は `SwipeHistoryMonitor` と同じローカルイベントモニタ。**`characters` ではなく keyCode で判定する**（矢印の characters は非印字でレイアウトにも依る）。扱ったイベントは消費するので、JS 側の `spaceScroll` と `viewer-src/keyboard.ts` の矢印スクロールには届かない |
| `SidebarInheritance` | 新しい窓を開くときに起点の窓（`SidebarInheritanceSource`。文書タブと空タブ）から引き継ぐ材料の採取。運ぶのは 3 つ——列挙の材料（`SidebarListingSeed`）と、ツリーの展開状態（pathKey → URL）と、タブとして開くときのサイドバー開閉。**展開は seed に混ぜない**（seed の `canApply(to:)` は「列挙の入力が同じか」を問うもので、展開は列挙の入力ではない）。表示 4 値は引き継がず、新しい窓は保存値から始まる |
| `DocumentlessWindows` | 文書を持たない窓（⌘T とタブバーの + が開く空タブ、⌘N の窓、ディレクトリを開いた窓）を開く口。窓そのものは文書タブと同じ `ViewerWindowController` で、`ViewerWindowOpening` の `.empty` / `.emptyWindow` / `.folder` で始まる（TASK-944）。⌘N の窓（`DocumentlessWindows.openWindow`）はタブに入れずに開く。⌘N で開いたことは生成時に `ViewerWindowController.openedAsNewWindow` へ記録し、タイトルの導出と、既存の窓を探す範囲の判定がこれを読む。起点の無い ⌘T の窓とは後から見分けられないためである（TASK-963）。窓は文書の窓と同じ `ViewerWindowManager.controllers` に載り、文書が入っても載せ替えない。起点の窓が無い空タブはホームを起点に、サイドバーを畳んで始まる。ディレクトリを開く窓（`DocumentlessWindows.openFolder`）は、同じフォルダーの一覧を本文に出している窓を、文書の有無を問わず文書の窓と同じ表（`ViewerWindowOpenPolicy.reusableWindow`）で再利用する。照合は本文の意図で行う（TASK-930.8）。文書の無い窓を起点にした現在のタブへの要求は、その窓の中で開く（`ViewerWindowOpenPolicy.documentlessHost`） |
| `ViewerDocumentWindow` | ビューアの `NSWindow`。タブバーの + と ⌘T を同じ生成経路（`AppDelegate.newWindowForTab`）へ送る |
| `DocumentFileDropView` | 描画面の上でファイルのドロップだけを受けるオーバーレイ。`hitTest` は常に nil で、通常のマウス入力は下へ通す。`install(on:)` が窓の内容を子として包み、`NSSplitView` の分割ペインを増やさない |
| `ViewerSplitViewController` | サイドバー＋コンテンツの `NSSplitViewController`。幅は 200〜480pt で `splitView.autosaveName` により起動をまたいで永続化する。`allowsSidebar` が false の種別では `toggleSidebar(_:)` と `setSidebarCollapsed(_:)` が no-op になり、**CLI の `--sidebar` を含む全開閉経路が止まる**。保存値へ記録するのは利用者の操作である `toggleSidebar(_:)` だけ。止まると `onCollapsedChange` が発火せず `SidebarStateStore.recordToggle` にも届かない |
| `ReferenceContextMenu` | ビューア本文のリンク/パス参照の ctrl+クリック(右クリック)で出す `NSMenu` の項目定義。並び・文言はサイドバーのコンテキストメニューと揃える |
| `GitCommandRunner` | git 実行を一元化する薄い `Process` ラッパ（無害化オプション前置・タイムアウト・プロセスグループ打ち切り）。git を呼ぶ全機能の共通土台 |
| `GitRepository` | ルート解決・追跡ファイル列挙・worktree 一覧・`.git/index` fingerprint の問い合わせ。`GitRepository+RemoteLink` の `remoteFileLink(forFileAt:)` が、サイドバーの「リンクをコピーする」向けに origin・HEAD ブランチ・リポジトリルート基準の相対パスを 1 回のリポジトリオープンで解決する（作れない条件はすべて nil へ畳む） |
| `RemoteForge` | リモートを Web で見せるホスティング（GitHub / GitLab / Bitbucket）。ホスト名の判定・メニューへ差し込む表示名・ファイルを指す URL の形式（`/blob/` ・ `/-/blob/` ・ `/src/`）をこの 1 型に集める。ブランチ名で指し permalink は作らない。自建て（GitHub Enterprise / self-managed GitLab）はホスト名で判別できないため対象外 |
| `GitCommandFileIndex` | 追跡ファイル索引のキャッシュ。全ウィンドウ・Quick Open で 1 個を共有し `git ls-files` の重複実行を防ぐ |
| `WorktreeCatalog` | 本体リポジトリごとの worktree 一覧キャッシュ（「最近使ったリポジトリ」メニューの階層表示用） |
| `GitStatusReader` / `GitStatusStore` | `git status --porcelain=v2` によるファイル状態の取得と、リポジトリルートと比較基準（`GitComparisonTarget`、窓ごと。[ビューアの操作 UI](./viewer-ui.md) 参照）単位のキャッシュ（サイドバーの状態バッジの供給元） |
| `GitIndexWatchHub` / `GitIndexWatch` | `.git/index` の監視。ウォッチャはアプリで 1 つのハブ（`GitIndexWatchHub`）が index ごとに 1 つ持ち、窓のサイドバー（`GitIndexWatch`）は購読するだけ。最後の購読が外れたら止め、変更は購読している全窓へ同じターンで配る。鍵は `GitRepository.indexURL` なので linked worktree は worktree ごとの index で別に見る。ハブは `ViewerWindowManagerFactory` が 1 個作り、`ViewerWindowDependencies` で窓へ配る。libgit2 のリポジトリは共有せず、操作ごとに開く（TASK-947.5） |
| `GitFolderStatus` | ファイル単位の状態から、フォルダー配下（再帰的）の変更有無を集約する純関数と値型（フォルダー行のバッジ用。git は呼ばない） |

---

## Viewer/ の主要コンポーネント

| コンポーネント | 責務 |
|---|---|
| `DocumentSource` | 窓が表示する文書の読み込みと監視。要求中の URL（`requestedURL`）の唯一の保持先で、ファイル監視・リネームの追従・削除検知を持ち、読み込みの結果を `ViewerContentState` へ書く。提示状態には触らない（ファイル切替で前のファイルの差分を捨てるのは `ViewerDocumentPresenter.openDocument`）。窓ごとに 1 つで、窓が持つ（TASK-947.4） |
| `ViewerStore` | 窓の提示状態（表示モード・差分・倍率・スクロールの復元位置・行番号・回転）を保持する `@Observable` のモデル。読み込みと監視は持たない |
| `ViewerLoadStarter.start` | 読み込みの**開始**。`nonisolated` なのが要点で、ここで作る `Task` はアクターを継承せず協調プールで即座に走る。`@MainActor` の文脈で `Task {}` を作ると、切り替えで積まれた他の仕事が捌けるまで読み込みが開始すらしない（実測 2026-09-01: 開始待ちの中央値 19.23ms → 0.03ms、切り替え全体でも 21.98ms → 19.07ms / TASK-571）。**`@MainActor` を付け直すと `ViewerStoreLoadStartTests` が落ちる。** `Task.detached` は使わない（pre-commit が禁止） |
| `ViewerContentState` | 読み込みが確定させた表示状態（content / fileType / filePath / rejectReason / 段階読み込み）の単一情報源。書き手は `DocumentSource` で、`ViewerStore` は同じ実体を init で受けて読む。窓ごとに 1 つ |
| `ShowLineNumbersSetting` | 行番号表示のライブ値と CLI の起動限り上書き。記録口を呼ぶのは利用者の変更だけ。`ViewerStore` が窓ごとに 1 つ持ち、出発点と記録口は `AppStores.lineNumberDefaults`（`WindowDefault<Bool>`）から窓ごとに受け取る |
| `ViewerWebView` | `WKWebView` を包む `NSViewRepresentable`。Mermaid/Markdown 等をレンダリング。HTML ファイルは直接ロードも可 |
| `ViewerContentView` | プレビュー領域の SwiftUI ビュー。フォルダー一覧とファイルの描画面の出し分けだけを持つ |
| `DocumentSurfaceStack` | 描画面への配線（倍率・スクロール位置・検索設定・参照クリック）と、非対応・読み込み中のオーバーレイ（スピナーの条件は `ViewerContentState.showsLoadingIndicator`。`FileType.rendersFromData` が true の種別＝PDF は `content` を使わないため、空判定だけだと見えている PDF の上に重なる）。**PDF だけを開いた窓では WKWebView を作らない**（生成の遅延であって破棄ではない。一度作った面は残す / TASK-564.7） |
| `PresentationIntent` / `PreviewTarget` | 本文が提示する対象（文書・フォルダー一覧）。窓ごとの `PresentationIntent` が持ち、書くのは利用者の操作を受けた入口だけで、サイドバーの選択・一覧の行からは導かない。サイドバー側の型へはインスタンスを渡さず、読み取りは `SidebarNavigatorHost.presentedTarget` だけ（[ADR 0013](../adr/0013-presentation-intent-before-sidebar-sync.md)。提示状態を 1 つの値で持つ点は [ADR 0002](../adr/0002-presentation-state-and-capabilities.md)） |
| `ViewerCapabilities` | 「いま何ができるか」を提示状態から導出する純粋な型。メニュー・ツールバー・コマンド実行はこれだけを見る |
| `DocumentRendering` | 表示中の文書へできることを表す port。宛先の違いで 2 群に分かれる——`DocumentSurfaceOperating`（倍率・検索・印刷・スクロール位置。**いま描いている 1 枚**へ振り分ける）と `DocumentSurfaceSyncing`（フォント・CSV 表示設定・ジャンプ可否・リネーム追随。**すべての面**へ配る）。実装は 2 つ——`WebViewDocumentRenderer`（WKWebView + ViewerBridge の JS を閉じ込める adapter）と `PDFDocumentRenderer`（`PDFView` の倍率計算と印刷を閉じ込める adapter / ADR 0009） |
| `DocumentSurfaces` | 窓が持つ描画面の束（WKWebView と `PDFView` の 2 枚）と、命令をどの面へ届けるかの決定。宛先を決めるのはこの型の `operating(on:)` / `syncingAll` だけで、メニュー・ツールバー・コマンドは種別を見ない。判定は**描画が確定した種別**（`ViewerContentState.fileType`）で行い、提示予定の URL では行わない |
| `FileListModel` / `FileListView` | サイドバーのファイル一覧・選択状態を管理する `@Observable` モデルと SwiftUI ビュー。一覧・git 状態・展開済みの行は 1 つの値（`FileListModel.Contents`）で持つ。一覧の着地・git 状態の着地・子リストの着地の契機ごとに、その値まるごとを書き込み口 `commit` へ 1 回だけ渡す（同じ値なら書かない。TASK-947.6）。保存先は一覧と git 状態の 2 つに分け、展開のたびに git 状態の読み手が再評価されないようにしてある。git 状態を反映してよいかは `FileListGitStatusGate` が判定する（ADR 0003） |
| `FileListRowActions` | サイドバーの行への操作（クリック・テーブル発の選択の書き戻し・行の動作）を、選択の書き込みと `FileListViewDelegate` への配送へ結び付ける規則。描画もジェスチャの認識も持たない。`FileListView` とキー操作（`FileListView+Keyboard`）は、認識した操作をここへ渡す |
| `SidebarTransientState` | サイドバーの**保存値の対を持たない**見せ方（名前フィルター）。窓ごとで永続化せず、再起動すれば必ず初期値へ戻る。保存値を持つ表示 4 値（`SidebarDisplayDefaults`）と分ける境界がこれ |
| `SidebarDisplayState` | サイドバー表示 4 値の**この窓でのライブ値**（ADR 0002「窓の状態」）。`settings` は `private(set)` で、書き込み口は利用者の操作（`apply`）と CLI のこの起動限りの上書き（`applyCLIOverride`）の 2 メソッドだけ。かつては `FileListModel` の 4 プロパティで、「入口は 1 本」を doc コメントで宣言していたが守られていなかった（`ViewerDisplayOptionsApplier` が直接代入）。区別を型に持たせた |
| `SidebarSelectionState` | サイドバーの選択（強調している行）と、その行を表で見せる追従。書き込み時に URL を native 裏打ちへ揃え、正規化キーも同時に採る。行番号は絞り込み後の一覧で決まるので、`FileListModel` に `SidebarSelectionHost` として問う。本文の提示はこの値から導かない（ADR 0013） |
| `SidebarPathBase` | 相対パスコピー・Quick Open の基準ディレクトリ（`rootDirectory` と、解決した `baseDirectory`）と、そこから決まる「変更のあるファイルのみ」の可否（`canFilterChangedFiles`）。相対パスの規則（`relativePathForCopy`）はここ 1 箇所に置く |
| `SidebarDisplayOverrides` | 窓の値（新しい窓なら保存された既定値、既存の窓なら今の値）へ重ねる「指定のあった値」。ADR 0002 の窓ごと **4 値すべて**（並び順・不可視・変更のみ・レイアウト）を持てる。出どころは CLI の `--sort` / `--hidden-files` / `--changed-only` だけで、起点の窓からは引き継がない。混ぜるのは `applied(to:)` の 1 箇所だけ |
| `HistoryButtonView` | 戻る/進むツールバーボタン（クリックで移動、長押し/右クリックで履歴メニュー） |
| `MarkdownImageEmbedder` | Markdown 記法 `![]()` と inline HTML の `<img src>` が指すローカル画像を base64 data URI に埋め込む前処理（CSP 対応） |
| `ReferenceResolver` | クリックされた href/パス参照を外部 URL・ローカルファイル・非対応に分類 |
| `PathRelativizer` | パスコピー時に絶対パスを基準ディレクトリからの相対パスに変換 |
| `BaseDirectoryDescriptor` / `BaseDirectoryIndicator` | 相対パスコピーと Quick Open の基準フォルダ（`gitRoot ?? workspaceRoot`）と、その表示。種別は git ルート / 通常フォルダ / **git リポジトリだが befold では扱えない**（libgit2 が開けない partial clone・reftable 等）の 3 つで、3 つ目はツールチップで git 機能が無効であることだけを伝える（失敗理由の種別は出さない） |
| `DirectoryLister` | サイドバー用のディレクトリ内ファイル/フォルダ一覧化 |
| `ViewerTheme` | キャンバス背景色の定義（ライト/ダーク、WebView との透過合わせ）。外部の HTML 文書だけは例外で、文書が canvas ごと所有するためこの色は使われない |
| `WebViewProxy` | SwiftUI 内部生成の WKWebView を AppKit 側（メニューアクション）へ橋渡しする弱参照ホルダー |
| `PDFViewProxy` | 同上の `PDFView` 版。面ごとに 1 つ持つ |
| `PDFPreviewView` | PDF の描画面。`ZoomingPDFView` を包む `NSViewRepresentable` で、`ViewerContentState.data` を `PDFDocument` にして `ZoomingPDFView.present(document:rotation:zoom:scrollFraction:)` へ渡すだけの薄い層。差し替えの順序をここには書かない（TASK-574.1） |
| `ZoomingPDFView` | `PDFView` のサブクラス。**この面への書き込みはすべてここを通る**（TASK-574.1）。文書の差し替え手順を `present(document:rotation:zoom:scrollFraction:)` が同期 1 本で持ち（文書 → 回転 → 倍率 → `layoutSubtreeIfNeeded()` → 位置）、保留状態を作らない。表示設定と一度きりの配線は `init` が済ませるので、未設定の面は存在できない。ピンチ（受け皿は `PDFMagnificationGesture`）と Ctrl+ホイールを倍率操作として受け、キーボードのスクロール（Space・↑↓・j/k・Shift 付き）を `PDFSurfaceLayout` の表で解決して滑らかに送る。倍率（1.0 = ページ全体が収まる）を面が覚え、リサイズのたびに `layout` で入れ直す（`autoScales` は使わない）。回転は**ファイル自身の向き（`/Rotate`）に足した角度**を `addedRotation` として面が覚え、記憶との差分だけ回す（ファイルの向きは `PDFPage.rotation` を変えると読み直せないため / #742）。回した結果は `ViewerDocumentPresenter.rotate(byDegrees:)` がライブ値へ追随させ、再読込で開いた時点の角度へ戻らないようにする。回転は `layout` を起こさないので、`rotate(byDegrees:)` が回した直後に同期で入れ直す（メインキューへ後回しにすると、切り替え時に続けて入る `initialZoom` を前のファイルの倍率で上書きする / TASK-572）。回した後は `CATransaction.flush()` で PDFKit にレイアウトを走らせ、そこで積まれたページレイヤーの `CAAnimation` を剥がす——剥がさないと、ページの矩形が回転前から回転後へ約 250ms かけて補間される過程が見える（TASK-576。この依存が壊れると補間が再び見え、`PDFSurfaceRotationTests.rotationLeavesNoLayerAnimations` が落ちる）。**`document` プロパティを override してはならない**——PDFKit がバックグラウンドから読むため、`@MainActor` 隔離の override は `SIGTRAP` で落ちる（TASK-567） |
| `PDFPageIndicatorModel` | PDF 面の「現在ページ / 総ページ数」。窓ごとに 1 個で、生成は `DocumentSurfaces` の 1 箇所だけ（`PDFFindModel` と同じ粒度・同じ置き場）。**面へは `PDFViewProxy` 越しに読むだけで何も書かない。** 値を溜めず、通知のたびに面から読み直すので、回転・倍率・文書の差し替えのどれでも次の通知で実態へ揃う。編集状態（`isEditing` / `draft`）と入力の検証（`pageJumpTarget(from:pageCount:)`）もここが持つ——View の `@State` に置くと SwiftUI の外から触れず、受け付けない入力の扱いをテストで固定できない。更新契機は `NSClipView` の bounds 変更と `.PDFViewDocumentChanged`——PDFKit の `.PDFViewPageChanged` は使わない（窓へ載せてもヘッドレスでは一度も飛ばず、`currentPage` も 0 のままでテストから測れない / TASK-578.1 の実測）。購読は `object: nil` で受けて発火時に同一性で絞る（スクロールビューは文書の差し替えで作り直されるため、インスタンスを固定すると無音で更新が止まる） |
| `PDFPageIndicator` | 現在ページを PDF の**左下**に重ねる常時表示。クリックすると数字入力へ変わり、ページ番号を打って確定するとそのページへ飛ぶ（TASK-578.2）。**`onTapGesture` ではなく `Button` を使う**——この面は AppKit がホストする `PDFView` の上に重なる SwiftUI で、実機ではタップジェスチャが合成クリックでも `AXPress` でも発火しなかった（右上の回転コントロールと同じく `Button` なら動く）。右上は回転と検索が排他で使っており、常時表示を足すと必ずどちらかと重なる。地は他のオーバーレイと同じ（`.regularMaterial` + `.separator` 枠）で、文字は `.secondary` に落とす。**総ページ数が 0 のときだけは自分で引っ込む**——「文書が無い」「面がまだ組み上がっていない」のどちらでも 0 になり、`1 / 0` を描いてしまうため |
| `ShortcutHintOverlay` | `ShortcutHintModel` の文言を本文の下端中央に重ねる。クリックを通し、アクセシビリティの階層には出さない（TASK-970） |
| `ViewerMenuValidator.validateFocusTraversalItem` | サイドバーと本文のあいだのフォーカス移動（⌘← / ⌘→ / TASK-584）の有効判定。**Tab は使わない**——web 面では Tab / Shift+Tab がブラウザ既定の文書内リンク送りに使われており、奪うと Markdown 文書のリンクをキーボードで辿れなくなる。⌘← は畳んでいるときだけ無効（行が無いサイドバーへ送っても宛先が消えるだけ）。**⌘← のサイドバー側「上位フォルダーへ移動」は廃止した**——上へ出る手段は ⌘↑ と delete で足り、Finder も ⌘← を上位移動には使わない。⌘→ は能力で絞らない |
| `DocumentSurfaceOperating.focusSurface` | キーボードのフォーカスを**いま描いている面**へ移す。宛先の決定は `DocumentSurfaces.operating(on:)` に乗る。CLI と Quick Open で開いた窓は本文にフォーカスを置き（契機を知っている呼び出し元が指示する。ワイヤ表現の `CLIOpenOptions` には足さない）、サイドバー由来のオープンはサイドバーに残す（TASK-581） |
| `FocusClaimingTextField` | PDF の面に重なる SwiftUI で使う一行入力欄（AppKit の `NSTextField` を `NSViewRepresentable` で包む）。**SwiftUI の `TextField` + `@FocusState` では打ち込めない**——この面は AppKit がホストする `PDFView` の上に重なる SwiftUI で、`isInputFocused = true` を入れても窓の first responder は `ZoomingPDFView` のままだった（実測 / TASK-578.2）。窓へ入った 1 周後に `makeFirstResponder` を呼んで明示的に移し、Enter と Esc も AppKit の `doCommandBy` で受ける。**この面に置く入力欄は必ずこの型を通す**——ページ番号（TASK-578.2）と検索バー（TASK-579）で同じ穴が 2 回開いたため、個別修正をやめて 1 つに寄せた。**閉じた後の戻し先はこの型では決めない**（`PDFViewProxy.focusSurface` が面に決め打つ） |
| `PDFMagnificationGesture` | ピンチを**倍率の増分**へ直して届ける入力アダプタ。認識器（`NSMagnificationGestureRecognizer`）の所有と、開始からの累積値を前回からの増分へ直す帳簿を持つ。面から分けてあるのは、これが「面であること」と無関係だから——倍率の意味と上下限は `ZoomingPDFView` 側にあり、こちらは PDF も倍率も知らない（TASK-577）。ピンチを `magnify(with:)` のオーバーライドだけに頼らないのは、内側の `PDFScrollView` が消費して上まで来ないことがあるため（TASK-568） |
| `PDFRotationOverlay` | PDF の右上に重ねる回転コントロール。メニューには置かない（その面を見ているときにしか意味が無い操作なので、対象の隣に置く）。**検索バーを開いている間は出さない**（どちらも右上なので重なる） |
| `PDFFindOverlay` | PDF の右上に重ねる検索バー（TASK-570）。web 面の `#mmd-bar` と同じ並び（入力欄・トグル・件数・前後移動・閉じる）。**トグルは大文字小文字の区別だけで、web 面よりも数が少ない**——PDFKit の検索は `.caseInsensitive` / `.literal` / `.backwards` しか受けず、単語一致・正規表現に対応する引数が無い（SDK ヘッダ実測）。`PDFPage.selectionForRange:` と `NSRegularExpression` で自前に組めばページ内に限り実現できるが、非同期検索の経路を丸ごと置き換えることになるので採らない |
| `PDFFindModel` | PDF 面の検索の状態（窓ごとに 1 個。`DocumentSurfaces` が持つ）。PDFKit の `beginFindString` で非同期に検索する——同期の `findString` は初回に文書全体のテキスト抽出を行い、実測で 150 ページの PDF に 152.4ms かかる（約 9 フレームのブロック）。非同期版は 0.0ms で戻り、通知をメインスレッドへ返すので `@MainActor` に閉じたまま扱える。**面へは書き込まない**（ハイライトと移動は `ZoomingPDFView` のメソッド経由。書き込み口を 1 つに保つ / TASK-574.1）。届いた一致は中身が現在の検索語かで受け入れる——`cancelFindString` は即座に止まらず通知は文書ごとに飛ぶので、同じ文書で検索し直すと前の検索の一致が新しい購読へ届く |
| `PDFSurfaceActions` | PDF 面と窓のあいだの受け渡し（倍率の通知・回転の要求）を 1 つにまとめた値。View の注入クロージャを 3 つ以下に保つため |
| `PDFSurfaceLayout` | PDF の面のレイアウト規則の単一の情報源。**換算だけを持ち、面を変更しない**（TASK-574.1）。「倍率 1.0 = ページ全体が収まる状態」の定義、フィット倍率、表示位置（文書全体に対する 0…1）の取得、スクロール余地、回転角の正規化、現在ページの索引（`currentPageIndex(of:)` / 定義は「面の中心より上端が上にあるページのうち最後のもの」。ページ間に余白があるので「中心を含むページ」だと該当なしになる。スクロール中に毎フレーム走るので二分探索する / TASK-578.1）、キーボードスクロールの割り当てと送り量（`keyboardScroll(forKey:shift:)` / `scrollAmount(for:in:)`）。**キーの割り当ては web 面（`viewer-src/keyboard.ts` の `resolveScrollKey`）と同じ**で、Space・↑↓・j/k・Shift 付きの半ページだけを受ける（← → や Page Up/Down は両面とも足さない）。送り量だけは違い、PDF の Space は**可視高ちょうど**（オーバーラップ無し）——ページ区切りがあるので重ねる必要がなく、縦フィット時にページ単位で読み進められる（TASK-577）。WebView 面の `ContentUpdatePlanner`（純関数）にあたる層で、書き込みは `ZoomingPDFView` が行う |
| `FileListEntryRow` | サイドバーとプレビュー内フォルダー一覧が共有する行表示（アイコン・名前・git 状態バッジ） |
| `GitStatusBadge` / `GitStatusBadgeView` | `GitFileStatus` / `GitFolderStatus` からバッジ文字・色への純粋な写像と、その描画。サイドバー行の右端に出す（ファイル行は変更種別の文字、フォルダー行は集約を示す `•`） |
| `SidebarTableViewLocator` | SwiftUI List の内部 NSTableView を取得するブリッジ |
| `UnsupportedFileView` | バイナリ等非対応ファイル用のプレースホルダービュー |
| `HTMLScriptsDisabledNotice` | 直接表示した HTML のスクリプトを実行していないことを、面の下で伝える 1 行（[HTML のスクリプト](./file-type-display.md#html-のスクリプト)） |

---

## ファイル監視

- `FileWatcher` は `DispatchSource.makeFileSystemObjectSource`（`.write` イベント）で
  ファイル本体とその親ディレクトリの両方を監視する
- エディタの atomic save（rename で inode が変わるケース）に追従できるよう、
  削除 → 再作成の検知と rename/move 追従（新パスへ監視を切り替え、`onRename` で通知）を行う
- 親フォルダが無くなっている間は、残っている一番近い祖先のフォルダを監視する（`FolderMonitor`）。
  同じ場所に親フォルダが戻ると、監視を付け直して 1 回通知する。祖先のフォルダの変化は通知しない
- 親フォルダが別の場所へ移されただけでは通知せず、移動先も追わない。その後、同じ場所に親フォルダだけが
  戻り、約 1.2 秒以内にファイルができなければ、ファイルの削除と同じく窓を閉じる
- 親フォルダより上のフォルダが移されたときは、移動に気づけない（既知の制約）。同じ場所に作り直されても
  監視を付け直せず、更新は届かない
- シンボリックリンクは実パスに解決して監視する。変化の判定だけは解決前のパスで行い、
  リンク先の張り替えも変化として扱う
- 親ディレクトリのイベントでは次のどれかに当たるときだけ通知する（`FolderEventFilter`）。すべてのイベントで通知すると、
  同じフォルダで別のファイルの作成や削除が続く間、デバウンスが置き直され続けて更新が届かない
  - 監視対象が存在しない
  - 監視対象の指紋（`FileFingerprint`。inode・サイズ・更新時刻）が、前回のイベントから変わった。
    監視の開始後と rename 追従後の最初のイベントは、必ず変わったものとして扱う
    （監視が有効になる前の変化を見落とさないため）
  - 途切れていたファイル本体の監視を再開できた。退避されたファイルに付いたままの監視を、
    作り直されたファイルへ付け直せたときも含む
- `GitIndexWatchHub` だけは `.git` 直下のイベントを毎回通知する設定
  （`notifiesOnEveryFolderEvent`）で使う。`git reset --soft` のように index を変えない操作の後も、
  差分を取り直すため
- 監視対象が存在しない間は同じフォルダの変化を毎回通知し、通知が届くたびに削除のグレース期間を
  数え直す。ファイルを消して作り直すビルドの途中で窓を閉じにくくするためで、変化が続く間は
  閉じないという保証ではない。次の場合はビルドの途中でも削除の約 1.2 秒後に窓が閉じうる
  - 削除の通知が届いた後、0.2 秒未満の間隔で変化が続く。デバウンスが置き直され続けて次の通知が
    届かず、グレース期間を数え直せない
  - 親フォルダごと消され、窓が閉じる前に同じ場所に作り直されなかった。フォルダだけでも先に戻れば
    通知が届き、そこからグレース期間を数え直す
- 表示中のファイルが変わらなければ、同じフォルダの CSS や画像が変わっても再描画しない。
  ビルドが HTML の後に CSS や画像を書き出すと、古い CSS や画像のまま表示が残ることがある
  （再読み込みで更新できる）
- イベント発生から既定 **0.2 秒のデバウンス**（`Debouncer`、`NSLock` で排他制御）後に読み込み・再描画する
- ファイル消失時はグレース期間後にウィンドウを閉じる。ゴミ箱への移動は削除として扱う

---

## 表示仕様

viewer.html・style.css・mermaid 初期化設定は BefoldKit の `Resources/` に同梱する。
表示仕様の本体は次の 2 文書にある（TASK-634 で分割）。

- [ファイル種別ごとの表示仕様](./file-type-display.md) — `.md` / `.mmd` / `.xml`（XSLT）/ PDF / CSV・TSV の扱い、印刷、キャンバスの所有者、種別ごとの表示幅
- [ビューアの操作 UI](./viewer-ui.md) — ズーム、キーボードスクロール、検索・文書内ジャンプの統合バー、表示モード切替、履歴、エラーパネル、ショートカット一覧、サイドバー

---

## リモート読み込みの遮断

ビューアは信頼できない文書を開くため、**文書を開いただけで外部ホストへリクエストが
出ない**ことを保つ。出てしまうと、IP・User-Agent・どの文書をいつ開いたかが相手に渡る。

**meta CSP の `img-src` はこの用途に使えない。** viewer.html は
`img-src 'self' data:` を宣言しているが、`file://` で読み込んだ文書では WebKit が
リモート画像の取得を検査しない（実測: リモートバッジが `naturalWidth = 78` で
デコードでき、`securitypolicyviolation` は 1 件も発火しない）。同じ宣言の
`script-src` / `frame-src` は効いているため、CSP 自体は読まれている。宣言は
多層防御として残すが、遮断を担うのは次の 2 層。

| 層 | 実体 | 守る範囲 |
|---|---|---|
| 一次（JS） | `viewer-src/markdown.ts` の `replaceRemoteImages()` | markdown / inline HTML。DOMParser で作った**切り離された文書**の上で `img[src^=http]` を代替表示へ置き換えるため、そもそもリクエストが出ない |
| 二次（ネイティブ） | `RemoteLoadBlocker`（`BefoldRenderKit/`） | JS を通らない直接 HTML モードと、サニタイザをすり抜けた参照。`WKContentRuleList` で `^https?://` / `^wss?://` を block する |

- 二次の適用点は `ViewerWebViewFactory.loadViewerHTML` の 1 箇所。ここが本体アプリ・
  QuickLook 拡張・直接 HTML モードすべての唯一の入口なので、「ブロッカ未適用のまま
  文書が描かれる」余地が構造的に無い（ルールリストの用意は非同期のため、適用の完了を
  待ってから読み込む）
- 一次の `replaceRemoteImages()` は**当たり付けの正規表現を置かず、常に DOMParser を
  通す**。かつては `/<img[^>]+src\s*=\s*["']?\s*https?:/iu` で DOM の往復を省いていたが、
  この形は「非 ASCII を 1 文字でも含む長い文書」で JSC が破滅的にバックトラックし、
  本文が空白のまま返らなくなる（TASK-548。実測: `<img>` 1 つの中の文字数に対して
  24,000 字 379ms / 48,000 字 1,512ms / 96,000 字 5,991ms / 192,000 字 23,666ms の二乗。
  同じ 192,000 字でも全 ASCII なら 1ms）。省ける DOM の往復は 772KB の文書でも 8ms しか
  ないので、判定式を差し替えるのではなく判定そのものを外してある。
  退行は `scripts/webview-smoke.swift` の `checkLargeNonASCIIDocumentRenders` が
  所要時間で検出する（JS 例外は出ないため、検出できるのは時間だけ）
- ルールリストを用意できなくても viewer.html のロードは必ず行う（fail-open）。
  ここで握りつぶすとビューアが空のままになり、「外部画像が出る」より重い故障になる。
  markdown 経路は一次防御が独立に守る
- `url-filter` の正規表現は選択（`|`）を受け付けない（実測: `^(file|data)://` は
  "Disjunctions are not supported yet" でコンパイルに失敗する）。このため
  「許可を列挙して残りを block」はできず、止めたいスキームを列挙する形になっている。
  `file:` / `data:` / `blob:` はどのルールにも一致しないのでそのまま通る
  （埋め込み画像の data URI がこれに当たる）
- 回帰は `scripts/webview-smoke.swift` の `checkExfilBlocked` が `naturalWidth` で測る
  （「画像バイトが取得されたか」を直接測る唯一の指標）。実在するホストを使う点が要件で、
  到達できない URL では遮断が外れていても `naturalWidth = 0` になり常に緑になる

---

## 自動アップデート

自動アップデートは **Sparkle 2**（`sparkle-project/Sparkle`）を用いる。`AppUpdaterController`
が `SPUStandardUpdaterController` を保持し、`SPUUpdaterDelegate` として appcast の
フィード URL を供給する。`updaterDelegate` は weak 参照のため、`AppDelegate` が
`AppUpdaterController` を strong に保持し続けることが生存条件になる。

| 要素 | 役割 |
|---|---|
| `SPUStandardUpdaterController` | Sparkle 標準のアップデータ本体（`AppUpdaterController` が `startingUpdater: false` で生成し、起動時に `start()`） |
| `AppUpdaterController: SPUUpdaterDelegate` | `feedURLString(for:)` で現在のチャンネルの appcast URL を返す |
| `UpdateChannel`（`befold/Updates/`） | stable / develop の 2 チャンネル切替（UserDefaults）。チャンネルごとに appcast フィード URL を持つ |

appcast の実体と DMG は配布サイト（Cloudflare Worker）が GitHub をプロキシしつつ
アップデートチェックを計測する構成。ダウンロード・署名検証・インストール・再起動は
Sparkle が担当する。

> 補足: 以前は GitHub Releases API を用いた自前実装だったが、Sparkle 2 へ移行済み。
> ライフサイクル所有権と Sparkle 結合の背景は
> [ADR 0001](../adr/0001-keep-appkit-app-lifecycle.md) を参照。

### 開発中機能を stable から隠す

現在、開発中機能のゲートは置いていない（TASK-485.16 で `FeatureGate` を型ごと撤去した）。
次に必要になったら、`DEBUG` ビルドまたは `AppVersion.isPrerelease(AppVersion.current)`
（dev タグのビルドは `1.x.y-dev.n` を名乗る）で判定する薄い型を置き直す。
前例は PR #559（TASK-485 / TASK-510）の `befold/App/FeatureGate.swift` で、git 履歴から戻せる。

---

## ファイル関連付け

Info.plist で以下を宣言する。

- `UTExportedTypeDeclarations`: 独自 UTI `com.degino.befold.mermaid-diagram`（拡張子 `mmd` / `mermaid`）、
  `com.degino.befold.source-code`
- `UTImportedTypeDeclarations`: `net.daringfireball.markdown`（`md` / `markdown`）をインポート
- `CFBundleDocumentTypes`: Mermaid（Owner）、Markdown（Alternate、iA Writer UTI 含む）、
  Source Code（多数の拡張子）、CSV/TSV、HTML をビューアとして登録

---

## 技術スタック

| 技術 | 用途 |
|---|---|
| Swift 6 / SwiftUI + AppKit | アプリ本体（macOS 14.2+、Strict Concurrency complete） |
| WKWebView | markdown・mermaid・各種ファイルのレンダリング |
| mermaid（npm 依存 → `mermaid.min.js` をコピーして同梱、遅延ロード） | Mermaid SVG レンダリング |
| markdown-it（npm 依存 → viewer-bundle.js に同梱） | `.md` ファイルの markdown → HTML 変換 |
| highlight.js（npm 依存 → viewer-bundle.js に同梱、common ビルド） | ソースコードのシンタックスハイライト |
| DOMPurify（npm 依存 → viewer-bundle.js に同梱） | markdown → HTML 変換結果のサニタイズ |
| github-markdown-css / highlight.js のテーマ CSS（npm 依存 → コピーして同梱） | Markdown 本文とコードハイライトのテーマ |
| Sparkle 2（SPM 依存） | 自動アップデート（appcast 取得・署名検証・インストール） |
| swift-argument-parser（SPM 依存） | CLI の引数解析（コマンド定義は `BefoldCLI` にある） |
| XcodeGen | `.xcodeproj` 生成（`project.yml` が単一の定義元） |
| Swift Package Manager | ビルド（`BefoldCore` / `BefoldKit` / `BefoldPDFProbe` / `BefoldRenderKit` / `BefoldCLI` / `befold` / `befold-cli` / `BefoldTestSupport` / `befoldTests` / `befoldCLITests` ほか） |
| SwiftLint / SwiftFormat | ビルドプラグインとして実行 |
| Swift Testing | ユニットテスト |

---

## テスト方針

「ロジックは厚く、GUI/OS 層は薄く」の方針を採る。

- **ユニットテスト（Swift Testing）**: FileWatcher（デバウンス・atomic save・シンボリックリンク・
  削除検知）、Debouncer、ViewerStore の状態遷移、`UpdateChannel`（`Updates/` はこの 1
  ファイルのみ。Sparkle 本体の挙動は自動テスト対象外）、App/ 配下の各種永続化ストアなど、
  ロジック層は `befoldTests/` で網羅する
- **WebView 連携**: viewer.html の JS（ズーム・検索・エラーパネル）は `WKWebView` と
  Swift Testing を組み合わせて検証する。実 WebView にロードさせるものは `befoldWebKitTests/`、
  実 PDFView を作るものは `befoldPDFTests/` に置き、CI はターゲットごとに別プロセスで回す
  （PDFView の解析が WebView のロードを止めるため。TASK-907 / TASK-948.3）
- **GUI/OS 層**（メニュー・State Restoration・ウィンドウ管理の見た目）は自動テスト対象外とし、
  リリース前の手動チェックリストで担保する

---

## スコープ外

- Windows / Linux 対応
- mermaid 以外のダイアグラム形式のネイティブレンダリング拡張
- エクスポート機能（SVG / PNG）
- テキスト編集機能（ビューア専用アプリ）
- AI 編集機能
