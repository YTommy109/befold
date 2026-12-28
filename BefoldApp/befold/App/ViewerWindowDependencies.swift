import AppKit
import BefoldKit
import Foundation

/// 窓の生成経路(`ViewerWindowManager` → `ViewerWindowController`)を素通しする共有物の束。
///
/// ここに入っているのはいずれも**アプリ全体で 1 個**の共有物。表示設定・ストアは `AppStores` が
/// 唯一のインスタンスを持ち、実行時の共有サービス(`GitIndexWatchHub`)は
/// `ViewerWindowManagerFactory` が 1 個だけ作る(`GitIndexWatchHubTests` が作り手を検査する)。
/// `mainMenu` だけは共有物ではなく、メインメニューの読み取り口。
/// マネージャもコントローラも中身を選ばず丸ごと受け渡すため、
/// 共有物を足すときに片方の経路だけ配線し忘れる形にならない。
///
/// **init に既定値を一切付けない。** 付けると構築点での渡し忘れがコンパイルエラーに
/// ならず、静かに別インスタンスになる(TASK-319。窓ごとに `DiffDisplayPreference` が
/// 生まれて 2 窓でトグルが同期しなかった)。この規則は
/// `SharedDependencyDefaultsTests` がこのファイルの宣言を読んで検証する。
///
/// 次のものは**意図的に入れていない**。
/// - `windowFrame`: `ViewerWindowController` は受け取らない。束へ入れると窓側から
///   見えるようになるが、これは「解決結果を書き戻さない」と決めた相手(TASK-583)なので
///   見える範囲を広げない。`ViewerWindowManager` の stored property のまま。
/// - `diffLoader`: 両側で型が違う(マネージャ側は非 Optional = `ViewerWindowBuilder` が唯一の持ち主、
///   コントローラは `GitDiffLoader?` で nil = 差分を取りに行かない)。1 フィールドへ
///   畳むとどちらかの性質を捨てることになるため、両側の引数として残す。
/// - `gitFileIndex` / `gitStatusStore`: 既定が「リポジトリを開かない縮退状態」で、
///   共有インスタンスの受け渡しではなく実装の選択。
@MainActor
struct ViewerWindowDependencies {
    let displayDefaults: SidebarDisplayDefaults
    let diffDisplayPreference: DiffDisplayPreference
    let findOptionsPreference: FindOptionsPreference
    let headingJumpLevelDefaults: WindowDefault<HeadingJumpLevels>
    let codeFontPreference: CodeFontPreference
    let csvNumberFormatPreference: CsvNumberFormatPreference
    let shortcutHintPreference: ShortcutHintPreference
    /// ボタンのショートカット表示がキーを引くメニュー。テストは `NSApp.mainMenu` を差し替えずにここへ渡す。
    let mainMenu: () -> NSMenu?
    let zoomStore: ZoomStore
    let sidebarCollapseDefaults: WindowDefault<Bool>
    let bookmarkStore: BookmarkStore
    let lineNumberDefaults: WindowDefault<Bool>
    /// `.git/index` の監視のハブ。同じ index を何窓で開いても監視は 1 つ(TASK-947.5)。
    let gitIndexWatchHub: GitIndexWatchHub
    /// サイドバーの上位フォルダー移動の上限(TASK-705)。本番値を指定するのは `ViewerWindowManagerFactory` だけ。
    let home: URL
}
