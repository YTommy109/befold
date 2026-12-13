import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// CLI 由来の表示オプション(`--line-numbers` / `--source` / `--sort` / `--sidebar`)が
/// openViewer の単一経路で適用されることを検証する。
///
/// 新規ウィンドウは init の override 引数、既に開いているウィンドウは重複抑止枝での適用と
/// 経路が分かれるが、**同じ結果になる**ことをここで固定する。かつて既存ウィンドウ向けには
/// applyDisplayOverrides という別経路があり、そちらだけが保存値を書き換えていた(TASK-413)。
/// コントローラ生成は MockedViewerWindowManager 経由でモック化しているため実 FS を踏まない。
/// サイドバー entries の並び替え結果そのものを見る検証は
/// ViewerWindowManagerDisplayOverridesIntegrationTests に残している。
@Suite
@MainActor
struct ViewerWindowManagerDisplayOverridesTests {
    private let file = URL(fileURLWithPath: "/mock/first.mmd")
    private let imageFile = URL(fileURLWithPath: "/mock/shot.png")

    /// 全フィールドを指定した表示オプション。CLIOpenOptions にフィールドが増えたら
    /// befoldCLITests の optionFieldsAreEnumeratedExhaustively が落ちるので、
    /// ここへ足し忘れたまま気付かない形にはならない。
    private var allOptions: CLIOpenOptions {
        CLIOpenOptions(sortOrder: .alphabetical, showLineNumbers: true, displayMode: .source, showSidebar: true)
    }

    @Test("既に開いているファイルを指定すると、そのウィンドウへ表示オプションが適用される")
    func openViewerAppliesOptionsToAlreadyOpenWindow() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsOnOpenWindow")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers[file.normalizedPathKey]?.first)
        #expect(!controller.store.showLineNumbers)
        #expect(!controller.isSourceMode)
        #expect(controller.fileListModel.display.sortOrder == .foldersFirst)
        #expect(controller.initialSidebarCollapsed)
        let sidebar = RecordingSidebarCollapsible()
        controller.sidebarCollapsible = sidebar

        fixture.manager.openViewer(for: file, options: allOptions)

        // 新しいウィンドウは作らず、開いているウィンドウへ届く。
        #expect(fixture.manager.controllers[file.normalizedPathKey]?.count == 1)
        #expect(controller.store.showLineNumbers)
        #expect(controller.isSourceMode)
        #expect(controller.fileListModel.display.sortOrder == .alphabetical)
        #expect(sidebar.requests == [false])
    }

    @Test("既存ウィンドウへの表示オプション適用でもツールバーが再同期される")
    func openViewerOnOpenWindowRefreshesToolbar() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsToolbarRefresh")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers[file.normalizedPathKey]?.first)
        let toolbar = try #require(controller.window?.toolbar)
        let liveItem = try #require(toolbar.items.first { $0.itemIdentifier == .init("lineNumbers") })
        // .mmd はレンダリング表示で行番号を出せず選択表示はオフのままなので、設定に追従するツールチップで測る。
        #expect(liveItem.toolTip == ViewerCommandTitles.lineNumbers(isShown: false))

        // 行番号だけを上書きする(他オプションの間接発火に頼れない経路)。
        fixture.manager.openViewer(for: file, options: CLIOpenOptions(showLineNumbers: true))

        #expect(liveItem.toolTip == ViewerCommandTitles.lineNumbers(isShown: true))
        // 設定がオンでも、出せない間は選択中に見せない(押せないのに選択中に見えるため)。
        let control = try #require(liveItem.view as? NSSegmentedControl)
        #expect(!control.isEnabled)
        #expect(!control.isSelected(forSegment: 0))
    }

    @Test("未指定(nil)のオプションは既に開いているウィンドウの状態を変えない")
    func openViewerLeavesUnspecifiedOptionsUntouched() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsUnspecified")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers[file.normalizedPathKey]?.first)
        let originalSortOrder = controller.fileListModel.display.sortOrder
        let originalSourceMode = controller.isSourceMode

        fixture.manager.openViewer(for: file, options: CLIOpenOptions(showLineNumbers: true))

        #expect(controller.store.showLineNumbers)
        #expect(controller.isSourceMode == originalSourceMode)
        #expect(controller.fileListModel.display.sortOrder == originalSortOrder)
    }

    /// ADR 0002「保存値の書き込み規則」の「保存値へ書くのは明示的なユーザーのモード選択だけ」。
    /// CLI の上書きはこの起動限りで、新規ウィンドウ・既存ウィンドウのどちらでも記憶を触らない。
    @Test("CLI の表示モード上書きは既存ウィンドウでも記憶を書き換えない")
    func openViewerOnOpenWindowDoesNotRecordDisplayMode() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsNoPersist")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers[file.normalizedPathKey]?.first)
        #expect(controller.documentPresenter.presentationMemory.displayMode(for: file) == .rendered)

        fixture.manager.openViewer(for: file, options: CLIOpenOptions(displayMode: .source))

        #expect(controller.documentPresenter.presentationMemory.displayMode(for: file) == .rendered)
    }

    /// フォルダーを開いた結果が既に開いているファイルへ解決される場合も、サイドバーの
    /// 強制表示は効く。options だけを適用して forceSidebarVisible を落とすと同型の穴が残る。
    @Test("既に開いているファイルでも forceSidebarVisible はサイドバーを開く")
    func openViewerOnOpenWindowHonorsForceSidebarVisible() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsForceSidebar")
        defer { fixture.closeAll() }
        let controller = try #require(
            fixture.manager.openViewer(for: file, options: CLIOpenOptions(showSidebar: false))
        )
        #expect(controller.initialSidebarCollapsed)
        let sidebar = RecordingSidebarCollapsible()
        controller.sidebarCollapsible = sidebar

        fixture.manager.openViewer(for: file, forceSidebarVisible: true)

        #expect(sidebar.requests == [false])
    }

    @Test("--diff / --compare は新規ウィンドウにも既存ウィンドウにも同じ結果で適用される")
    func diffModeAndComparisonTargetAreApplied() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsDiff")
        defer { fixture.closeAll() }
        let options = CLIOpenOptions(displayMode: .diff, comparisonTarget: .head)

        let opened = try #require(fixture.manager.openViewer(for: file, options: options))
        #expect(opened.store.displayMode == .diff)
        #expect(opened.store.comparisonTarget == .head)

        // 既存ウィンドウは別の状態から出発させ、適用で追随することを確かめる。
        opened.documentPresenter.setComparisonTarget(.defaultBranch)
        opened.documentPresenter.applyDisplayMode(.rendered)
        fixture.manager.openViewer(for: file, options: options)
        #expect(fixture.manager.controllers[file.normalizedPathKey]?.count == 1)
        #expect(opened.store.displayMode == .diff)
        #expect(opened.store.comparisonTarget == .head)
    }

    @Test("--line は新規・既存のどちらでも行指定の要求を置き、指定のたびに通し番号が進む")
    func lineRequestIsRecordedWithIncreasingID() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsLine")
        defer { fixture.closeAll() }
        let options = CLIOpenOptions(displayMode: .source, line: 12)

        let opened = try #require(fixture.manager.openViewer(for: file, options: options))
        let first = try #require(opened.store.revealLineRequest)
        #expect(first.line == 12)
        #expect(first.path == file.normalizedPathKey)

        // 同じ行を続けて指定しても、通し番号が進むので再配達される。
        fixture.manager.openViewer(for: file, options: options)
        let second = try #require(opened.store.revealLineRequest)
        #expect(second.line == 12)
        #expect(second.serial == first.serial + 1)
    }

    @Test("行指定が無ければ要求は置かれない")
    func noLineMeansNoRequest() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsNoLine")
        defer { fixture.closeAll() }

        let opened = try #require(fixture.manager.openViewer(for: file, options: CLIOpenOptions(displayMode: .source)))

        #expect(opened.store.revealLineRequest == nil)
    }

    @Test("--diff だけなら比較基準は窓の現在値を保つ")
    func diffWithoutCompareKeepsComparisonTarget() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsDiffKeepsTarget")
        defer { fixture.closeAll() }
        let opened = try #require(fixture.manager.openViewer(for: file))
        opened.documentPresenter.setComparisonTarget(.defaultBranch)

        fixture.manager.openViewer(for: file, options: CLIOpenOptions(displayMode: .diff))

        #expect(opened.store.comparisonTarget == .defaultBranch)
    }

    @Test("--new-window は同じファイルが開いていても新しいウィンドウを作る")
    func newWindowDispositionDoesNotReuseWindow() {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "OptionsNewWindow")
        defer { fixture.closeAll() }
        let options = CLIOpenOptions(opensInNewWindow: true)
        fixture.manager.openViewer(for: file)

        fixture.manager.openViewer(for: file, options: options, disposition: options.openDisposition)

        #expect(fixture.manager.controllers[file.normalizedPathKey]?.count == 2)
        #expect(CLIOpenOptions().openDisposition == .currentTab)
    }

    /// 降格規則は ViewerDisplayMode.supported(for:) の 1 箇所（ADR 0002）。
    /// ソース表示を持たない種別へ --source を渡しても、その規則を通って .rendered に落ちる。
    @Test("ソース表示を持たない種別への --source は新規・既存のどちらの経路でも降格する")
    func sourceModeOverrideIsDemotedForUnsupportedType() throws {
        let fixture = MockedViewerWindowManager(files: [imageFile], prefix: "OptionsDemotion")
        defer { fixture.closeAll() }

        fixture.manager.openViewer(for: imageFile, options: CLIOpenOptions(displayMode: .source))
        let controller = try #require(fixture.manager.controllers[imageFile.normalizedPathKey]?.first)
        #expect(!controller.isSourceMode)

        fixture.manager.openViewer(for: imageFile, options: CLIOpenOptions(displayMode: .source))

        #expect(!controller.isSourceMode)
    }

    @Test(
        "新規ウィンドウは options.showSidebar に従って開閉状態が決まる",
        arguments: [(true, false), (false, true)]
    )
    func sidebarVisibleOverrideDeterminesInitialCollapse(visible: Bool, expectedCollapsed: Bool) throws {
        let fixture = MockedViewerWindowManager(
            files: [file], prefix: "SidebarOverrideInitial-\(visible)"
        )
        defer { fixture.closeAll() }

        let controller = try #require(
            fixture.manager.openViewer(for: file, options: CLIOpenOptions(showSidebar: visible))
        )

        #expect(controller.initialSidebarCollapsed == expectedCollapsed)
    }

    @Test("showSidebar 未指定(nil)なら最後の操作の開閉状態で開く")
    func sidebarVisibleOverrideNilUsesLastToggle() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "SidebarOverrideNil")
        defer { fixture.closeAll() }
        fixture.sidebarCollapseDefaults.record(false)

        let controller = try #require(
            fixture.manager.openViewer(for: file, options: CLIOpenOptions(showSidebar: nil))
        )

        #expect(!controller.initialSidebarCollapsed)
    }
}
