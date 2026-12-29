import BefoldKit
import Foundation

/// アプリ全体で 1 個ずつ持つ永続化ストアと表示設定の一式。
///
/// これらは**アプリ全体で共有されることが設計上の前提**で、機能ごとに生成し直すと
/// 片方のウィンドウでのトグルがもう片方へ伝わらない、CLI と GUI で書き込みが衝突する、
/// といった形で静かに壊れる(実例: `DiffDisplayPreference` が窓ごとに生成され 2 窓で
/// トグルが同期しなかった = TASK-319)。
///
/// 個別に引数で配ると渡し忘れがコンパイルエラーにならないため、**束ねた 1 個を配る**。
/// 受け取り側が同じ `AppStores` を持っている限り、共有は構造として保たれる。
@MainActor
struct AppStores {
    /// 設定の置き場。ストアはすべてこれを受け取る。本番では `AppDelegate` が `UserDefaults.standard` を渡す。
    let storage: any KeyValueStorage
    let sessionStore: SessionStore
    let recentDocumentsStore: RecentDocumentsStore
    let bookmarkStore: BookmarkStore
    let recentRepositoriesStore: RecentRepositoriesStore
    let displayDefaults: SidebarDisplayDefaults
    let diffDisplayPreference: DiffDisplayPreference
    let findOptionsPreference: FindOptionsPreference
    let headingJumpLevelDefaults: WindowDefault<HeadingJumpLevels>
    let codeFontPreference: CodeFontPreference
    let csvNumberFormatPreference: CsvNumberFormatPreference
    let shortcutHintPreference: ShortcutHintPreference
    let zoomStore: ZoomStore
    /// サイドバー開閉の保存値(ADR 0002「窓の状態」)。ライブ値は窓ごと(`ViewerSplitViewController`)にあり、
    /// これは起点の窓が無い新規ウィンドウと再起動後の初期値にだけ使う。書くのは利用者の開閉操作だけで、
    /// 窓を開いただけでは書かない(解決結果を書くと、利用者の選択ではない値が保存値を上書きする)。
    let sidebarCollapseDefaults: WindowDefault<Bool>
    /// 行番号表示の保存値。ライブ値は窓ごとの `ShowLineNumbersSetting`。
    let lineNumberDefaults: WindowDefault<Bool>
    /// 新しいウィンドウの出発点になる寸法。アプリ全体で 1 個(TASK-583)。
    let windowFrame: WindowFrameStore
    /// 「最近使ったリポジトリ」メニューの階層化に使う worktree 一覧キャッシュ。
    /// git 呼び出しは起動時と新規リポジトリ記録時の非同期解決だけで、メニュー構築では読むだけ。
    let worktreeCatalog = WorktreeCatalog()

    init(storage: any KeyValueStorage) {
        self.storage = storage
        SettingsMigration.run(on: storage)
        sessionStore = SessionStore(storage: storage)
        recentDocumentsStore = RecentDocumentsStore(storage: storage)
        bookmarkStore = BookmarkStore(storage: storage)
        recentRepositoriesStore = RecentRepositoriesStore(storage: storage)
        displayDefaults = SidebarDisplayDefaults(storage: storage)
        diffDisplayPreference = DiffDisplayPreference(storage: storage)
        findOptionsPreference = FindOptionsPreference(storage: storage)
        headingJumpLevelDefaults = WindowDefault(storage: storage, key: SettingKeys.headingJumpLevels)
        codeFontPreference = CodeFontPreference(storage: storage)
        csvNumberFormatPreference = CsvNumberFormatPreference(storage: storage)
        shortcutHintPreference = ShortcutHintPreference(storage: storage)
        zoomStore = ZoomStore(storage: storage)
        sidebarCollapseDefaults = WindowDefault(storage: storage, key: SettingKeys.sidebarLastToggledCollapsed)
        lineNumberDefaults = WindowDefault(storage: storage, key: SettingKeys.showLineNumbers)
        windowFrame = WindowFrameStore(storage: storage)
    }
}
