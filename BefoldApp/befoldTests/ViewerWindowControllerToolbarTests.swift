import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ツールバー項目の構成・状態・ファイル切替に伴うライブ更新を検証する unit テスト。
/// store に InMemoryFileReader + MockFileWatcher を注入する。
/// switchFile の存在ガードが store.fileReader 経由になった(TASK-116.12)ため、
/// 切替時のツールバー更新も InMemoryFileReader でモック化して unit で検証する。
/// コンテンツペインはプレースホルダ(ViewerWindowControllerFixture)のため、
/// WebView に依存する検証はこのスイートに置かない。
@Suite(testTimeLimit())
@MainActor
struct ViewerWindowControllerToolbarTests {
    private func makeController(
        file: URL, contents: String = "graph TD;", extraFiles: [URL] = [],
        bookmarkStore: BookmarkStore? = nil, diffDisplayPreference: DiffDisplayPreference? = nil
    ) -> ViewerWindowController {
        ViewerWindowControllerFixture(
            file: file, extraFiles: extraFiles, contents: contents,
            prefix: "ViewerWindowControllerToolbarTests", bookmarkStore: bookmarkStore,
            diffDisplayPreference: diffDisplayPreference
        ).controller
    }

    @Test(
        "既定アイテム順・戻る/進むアイテムの isNavigational・初期無効状態を1つのウィンドウで検証する"
    )
    func defaultItemsAreOrderedNavigationalAndInitiallyDisabled() throws {
        let controller = makeController(file: URL(fileURLWithPath: "/mock/a.mmd"))
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)

        // 既定アイテムは サイドバー開閉/仕切り/戻る/進む/可変スペース/行番号/
        // モード切替(レンダリング|ソース)/差分/差分レイアウト/スペース/ブックマーク の順(TASK-934)。
        // 差分と差分レイアウトを 1 つのまとまりにし、スペースでブックマークと分ける。
        let toolbarController = try #require(controller.toolbarController)
        let identifiers = toolbarController.toolbarDefaultItemIdentifiers(toolbar)
        #expect(identifiers == [
            .toggleSidebar, .sidebarTrackingSeparator,
            .init("historyBack"), .init("historyForward"),
            .flexibleSpace, .init("lineNumbers"), .init("modeToggle"),
            .init("diff"), .init("diffLayout"), .space, .init("bookmark"),
        ])

        for identifier in ["historyBack", "historyForward"] {
            let item = try #require(toolbarController.toolbar(
                toolbar, itemForItemIdentifier: .init(identifier), willBeInsertedIntoToolbar: false
            ))
            // 戻る・進むアイテムはナビゲーション項目としてタイトルより先頭側に配置される
            #expect(item.isNavigational, "\(identifier) は isNavigational であるべき")

            // 履歴が無い間、戻る・進むアイテムは無効
            let button = try #require(item.view as? HistoryButtonView)
            #expect(button.isEnabled == false, "\(identifier) は初期状態で無効のはず")
        }
    }

    @Test("履歴が積まれると戻るアイテムが有効になる")
    func historyButtonFollowsNavigationHistory() throws {
        let fileA = URL(fileURLWithPath: "/mock/a.mmd")
        let fileB = URL(fileURLWithPath: "/mock/b.mmd")
        let controller = makeController(file: fileA, extraFiles: [fileB])
        defer { controller.close() }
        let items = try #require(controller.window?.toolbar?.items)
        let backItem = try #require(items.first { $0.itemIdentifier == .init("historyBack") })
        let button = try #require(backItem.view as? HistoryButtonView)
        #expect(button.isEnabled == false)

        // 履歴の写しではなく NavigationHistory を直接読むため、
        // 履歴が動けばツールバーの有効状態もそのまま追随する(TASK-458)。
        controller.switchFile(to: fileB)
        #expect(controller.navigationHistory.canGoBack == true)
        #expect(button.isEnabled == true, "履歴が積まれたら戻るアイテムは有効になるはず")

        controller.navigateHistory(by: -1)
        #expect(controller.navigationHistory.canGoBack == false)
        #expect(button.isEnabled == false, "先頭へ戻ったら戻るアイテムは無効に戻るはず")
    }

    @Test("ブックマークボタンをクリックすると状態がトグルされ選択表示に反映される")
    func bookmarkItemTogglesOnClick() throws {
        let controller = makeController(file: URL(fileURLWithPath: "/mock/a.mmd"))
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)

        let item = try #require(toolbar.items.first { $0.itemIdentifier == .init("bookmark") })
        let button = try #require(item.view as? NSSegmentedControl)
        #expect(!button.isSelected(forSegment: 0))

        controller.toggleBookmark(nil)

        #expect(button.isSelected(forSegment: 0))

        controller.toggleBookmark(nil)

        #expect(!button.isSelected(forSegment: 0))
    }

    @Test("行番号アイテムはコード表示中のみ有効")
    func lineNumbersItemEnabledOnlyForCodeContent() async throws {
        let codeController = makeController(file: URL(fileURLWithPath: "/mock/a.swift"), contents: "let x = 1")
        defer { codeController.close() }
        let codeToolbar = try #require(codeController.window?.toolbar)
        // fileType は非同期読み込みの完了(apply())と同時にのみ確定するため、完了を待つ。
        // 壁時計予算のポーリング(waitUntilOnMainActor)ではなく loadTask を await する。
        // full suite では多数の `@MainActor` スイートがメインアクターを占有するため、
        // メインアクターの一巡に 5〜8 秒かかることがあり(TASK-327 の実測)、10 秒予算の
        // ポーリングは負荷次第で読み込み完了前に尽きて失敗していた。await なら混雑は
        // 遅延になるだけで失敗にはならない(上限はスイートの .timeLimit が担保する)。
        await codeController.source.loadTask?.value

        codeController.toolbarController?.refreshToolbarState()

        let codeToolbarController = try #require(codeController.toolbarController)
        let codeButton = try #require(codeToolbarController.toolbar(
            codeToolbar, itemForItemIdentifier: .init("lineNumbers"), willBeInsertedIntoToolbar: false
        )?.view as? NSSegmentedControl)
        #expect(codeButton.isEnabled == true)

        let previewController = makeController(file: URL(fileURLWithPath: "/mock/b.mmd"))
        defer { previewController.close() }
        let previewToolbar = try #require(previewController.window?.toolbar)
        let previewToolbarController = try #require(previewController.toolbarController)
        let previewItem = try #require(previewToolbarController.toolbar(
            previewToolbar, itemForItemIdentifier: .init("lineNumbers"), willBeInsertedIntoToolbar: false
        ))
        let previewButton = try #require(previewItem.view as? NSSegmentedControl)
        #expect(previewButton.isEnabled == false)
    }

    /// コード種別は保存モードが .rendered でも実際にはソースを出しているため、
    /// 選べないプレビュー側が選択済みに見えないこと(effectiveDisplayMode)まで測る。
    @Test("モード切替セグメントの有効状態と選択はファイル種別で決まる", arguments: [
        // (ファイル名, 内容, プレビュー有効, ソース有効, ソース側が選択済み)
        ("a.mmd", "graph TD;", true, true, false), // レンダリング可能なテキスト: 両方有効・プレビュー選択
        ("a.swift", "let x = 1", false, true, true), // コード: プレビュー不可・ソース固定
    ])
    func modeToggleReflectsFileType(
        name: String, contents: String, previewEnabled: Bool, sourceEnabled: Bool, sourceSelected: Bool
    ) async throws {
        let controller = makeController(file: URL(fileURLWithPath: "/mock/\(name)"), contents: contents)
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)
        // fileType は非同期読み込みの完了(apply())と同時に確定するため、完了を待つ。
        await controller.source.loadTask?.value

        controller.toolbarController?.refreshToolbarState()

        let liveItem = try #require(toolbar.items.first { $0.itemIdentifier == .init("modeToggle") })
        let segmented = try #require(liveItem.view as? NSSegmentedControl)
        #expect(segmented.isEnabled(forSegment: 0) == previewEnabled)
        #expect(segmented.isEnabled(forSegment: 1) == sourceEnabled)
        #expect(segmented.selectedSegment == (sourceSelected ? 1 : 0))
        #expect(segmented.segmentCount == ModeSegments.all.count)
    }

    /// ⌘\\ やメニューからレイアウトを変えたときも、実アイテムのオン・オフが追従する。
    /// view ベースのアイテムは validate を通らないため、再同期でしか更新されない(ADR 0002)。
    @Test("差分レイアウトの変更がレイアウトボタンの選択表示へ反映され、読み上げ名は機能名のまま")
    func diffLayoutChangeUpdatesLayoutButton() async throws {
        let file = URL(fileURLWithPath: "/mock/a.swift")
        let preference = DiffDisplayPreference(storage: InMemoryKeyValueStorage())
        let controller = makeController(file: file, contents: "let x = 1", diffDisplayPreference: preference)
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)
        await controller.source.loadTask?.value
        let item = try #require(toolbar.items.first { $0.itemIdentifier == .init("diffLayout") })
        let button = try #require(item.view as? NSSegmentedControl)

        preference.layout = .inline
        controller.toolbarController?.refreshToolbarState()
        #expect(!button.isSelected(forSegment: 0))
        #expect(button.accessibilityLabel() == ViewerCommandTitles.diffLayout)

        preference.layout = .sideBySide
        controller.toolbarController?.refreshToolbarState()
        #expect(button.isSelected(forSegment: 0))
        #expect(button.accessibilityLabel() == ViewerCommandTitles.diffLayout)
    }

    /// 差分のオン・オフは行番号ボタンと同じくボタンの選択表示とツールチップで示す。
    /// 差分を出している間も、側のセグメントはいまの側(ソース)を指したまま。
    @Test("差分ボタンはオンで 選択表示 になり、セグメントは側を指したまま")
    func diffButtonReflectsDiffState() async throws {
        let controller = makeController(file: URL(fileURLWithPath: "/mock/a.swift"), contents: "let x = 1")
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)
        await controller.source.loadTask?.value
        let item = try #require(toolbar.items.first { $0.itemIdentifier == .init("diff") })
        let button = try #require(item.view as? NSSegmentedControl)
        let segmented = try #require(
            toolbar.items.first { $0.itemIdentifier == .init("modeToggle") }?.view as? NSSegmentedControl
        )
        #expect(!button.isSelected(forSegment: 0))
        #expect(item.toolTip == ViewerCommandTitles.diff(isShown: false))
        // フィクスチャは git 管理外に解決されるため、差分を選べる未解決の状態へ戻す
        // (`diffButtonFollowsGitFacts` と同じ手順)。
        await controller.sidebar.awaitSettled()
        controller.fileListModel.pathBase.baseDirectory = nil
        controller.gitContextDidChange()

        controller.toggleDiff(nil)
        #expect(controller.displayMode == .diff)
        #expect(button.isSelected(forSegment: 0))
        #expect(item.toolTip == ViewerCommandTitles.diff(isShown: true))
        // 状態はボタンのラベルと » メニューの題名に載る(全窓で共有する画像の説明には載せない)。
        #expect(button.accessibilityLabel() == ViewerCommandTitles.diff(isShown: true))
        #expect(item.menuFormRepresentation?.title == ViewerCommandTitles.diff(isShown: true))
        #expect(segmented.selectedSegment == ModeSegments.index(for: .source))
    }

    // MARK: - git の事実に応じた差分ボタン(TASK-438.2)

    /// ADR(libgit2 移行)の Fallback: git が使えないときは差分表示モードを選択不可にする。
    /// ボタンの有効判定は `ViewerCapabilities` 経由なので、メニュー側と条件が割れない。
    ///
    /// `gitContextDidChange()` が再同期まで行うことも同時に固定する。ここを呼ばないと、
    /// git 状態が届いてもボタンは古い有効判定のまま残る。
    @Test("git の事実で差分ボタンの有効判定が決まる")
    func diffButtonFollowsGitFacts() async throws {
        let directory = URL(fileURLWithPath: "/mock")
        let file = directory.appendingPathComponent("a.swift")
        let controller = makeController(file: file, contents: "let x = 1")
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)
        await controller.source.loadTask?.value
        let item = try #require(toolbar.items.first { $0.itemIdentifier == .init("diff") })
        let diffButton = try #require(item.view as? NSSegmentedControl)
        let model = controller.fileListModel
        // 一覧・git 取得の着地を先に済ませる。走行中の取得が後から着地すると、
        // 以降の applyGitStatus が発行順序ガードで保留され判定がぶれる。
        await controller.sidebar.awaitSettled()

        // 未解決の間は選べるまま(初期表示で無効→有効の入れ替わりを作らない)。
        // フィクスチャの git 読み取りは無効なので、解決済み(= git 管理外)になっている
        // 初期値をいったん未解決へ戻す。
        model.pathBase.baseDirectory = nil
        controller.gitContextDidChange()
        #expect(diffButton.isEnabled)

        // git 管理外・扱えないリポジトリと確定したら不可。
        model.pathBase.baseDirectory = BaseDirectoryDescriptor(
            rootLookup: .notARepository, workspaceRoot: directory
        )
        controller.gitContextDidChange()
        #expect(!diffButton.isEnabled)
        #expect(!controller.capabilities.canSelect(.diff))

        model.pathBase.baseDirectory = BaseDirectoryDescriptor(
            rootLookup: .undetermined, workspaceRoot: directory
        )
        controller.gitContextDidChange()
        #expect(!diffButton.isEnabled)

        // git リポジトリ + 変更ありなら選べる。
        model.pathBase.baseDirectory = BaseDirectoryDescriptor(
            rootLookup: .root(directory), workspaceRoot: directory
        )
        model.applyGitStatus(
            SidebarGitStatus(
                repositoryRootKey: directory.normalizedPathKey,
                statuses: [file.normalizedPathKey: GitFileStatus(worktreeChange: .modified)]
            ),
            for: model.entriesDirectory, sequence: 1000
        )
        controller.gitContextDidChange()
        #expect(diffButton.isEnabled)

        // 変更が無いと確定したら不可(押しても黙ってソース表示へ戻るだけだった経路)。
        model.applyGitStatus(
            SidebarGitStatus(repositoryRootKey: directory.normalizedPathKey, statuses: [:]),
            for: model.entriesDirectory, sequence: 1001
        )
        controller.gitContextDidChange()
        #expect(!diffButton.isEnabled)
    }

    // MARK: - 外部からの状態変更に伴う再同期

    @Test("GUI のトグルを経ないブックマーク変更も refreshToolbarState() で実アイテムへ反映される")
    func refreshToolbarStateAppliesExternalBookmarkChange() throws {
        let file = URL(fileURLWithPath: "/mock/a.mmd")
        let bookmarkStore = BookmarkStore(
            storage: InMemoryKeyValueStorage()
        )
        let controller = makeController(file: file, bookmarkStore: bookmarkStore)
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)
        let liveItem = try #require(toolbar.items.first { $0.itemIdentifier == .init("bookmark") })
        let button = try #require(liveItem.view as? NSSegmentedControl)
        #expect(!button.isSelected(forSegment: 0))

        // CLI 転送など、ウィンドウのトグル操作を経ずストアだけが変わる経路を模す。
        bookmarkStore.toggle(file)
        controller.toolbarController?.refreshToolbarState()

        #expect(button.isSelected(forSegment: 0))
    }

    // MARK: - ファイル切替に伴うライブ更新

    @Test("ファイル切替でブックマークボタンが新ファイルの状態に、戻るアイテムが履歴の有無に更新される")
    func fileSwitchUpdatesBookmarkAndHistoryToolbarItemsLive() async throws {
        let fileA = URL(fileURLWithPath: "/mock/a.mmd")
        let fileB = URL(fileURLWithPath: "/mock/b.mmd")
        let controller = makeController(file: fileA, extraFiles: [fileB])
        defer { controller.close() }
        let toolbar = try #require(controller.window?.toolbar)

        let bookmarkItem = try #require(toolbar.items.first { $0.itemIdentifier == .init("bookmark") })
        let bookmarkButton = try #require(bookmarkItem.view as? NSSegmentedControl)
        let historyItem = try #require(toolbar.items.first { $0.itemIdentifier == .init("historyBack") })
        let historyButton = try #require(historyItem.view as? HistoryButtonView)
        #expect(historyButton.isEnabled == false)

        controller.toggleBookmark(nil)
        #expect(bookmarkButton.isSelected(forSegment: 0))

        controller.switchFile(to: fileB)

        // ファイル切替で履歴ができると戻るアイテムが有効になる(即時反映)
        #expect(historyButton.isEnabled == true)
        // toolbar(_:itemForItemIdentifier:willBeInsertedIntoToolbar:) は呼び出しごとに
        // 現在の store 状態から新規にアイテムを生成する。ツールバーのカスタマイズ等で
        // アイテムが再生成される経路でも、履歴あり状態が反映されることを確認する。
        let historyToolbarController = try #require(controller.toolbarController)
        let recreatedHistoryItem = try #require(historyToolbarController.toolbar(
            toolbar, itemForItemIdentifier: .init("historyBack"), willBeInsertedIntoToolbar: false
        ))
        #expect((recreatedHistoryItem.view as? HistoryButtonView)?.isEnabled == true)
        // onContentReloaded はファイル読み込み完了後に非同期で発火するため、ブックマークの
        // 反映のみポーリングで待つ。
        await waitUntilOnMainActor { !bookmarkButton.isSelected(forSegment: 0) }
        #expect(!bookmarkButton.isSelected(forSegment: 0))

        controller.navigateHistory(by: -1)
        #expect(historyButton.isEnabled == false)
    }
}
