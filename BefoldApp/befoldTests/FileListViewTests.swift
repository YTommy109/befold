@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import SwiftUI
import Testing

/// サイドバーで矢印キー選択してもプレビュー内容が変わらない問題の回帰テスト。
/// `selectNext()` / `selectPrevious()` が選択インデックスを進める/戻すだけでなく、
/// 選択先がファイルなら `onSelect` を呼んで表示を追従させることを検証する。
@Suite
@MainActor
struct FileListViewTests {
    /// スパイの生存を保つ入れ物(`FileListView.delegate` は弱参照)。
    private let delegates = FileListViewDelegateStore()

    private func makeView(
        entries: [FileListEntry],
        selection: FileListEntry.ID?,
        currentDirectory: URL = URL(fileURLWithPath: "/tmp/FileListViewTests"),
        onNavigate: @escaping (URL) -> Void = { _ in },
        onSelect: @escaping (URL) -> Void
    ) -> FileListView {
        let model = FileListModel(
            currentDirectory: currentDirectory,
            entries: entries,
            selection: selection
        )
        return FileListView(
            model: model,
            delegate: delegates.makeSpy(onSelect: onSelect, onNavigate: onNavigate)
        )
    }

    /// `openElsewhereEntries` は項目を数える単一情報源なので、ここが表から抜けると
    /// その開き先の入口が 1 つも無くなる（スライド窓を開く経路は他に無い / TASK-593.2）。
    @Test("サイドバーの「別の場所で開く」項目は新しいタブ・新しいウィンドウ・スライドモードを持つ")
    func openElsewhereEntriesCoverTabWindowAndSlide() {
        #expect(
            SidebarContextMenu.openElsewhereEntries.map(\.disposition)
                == [.newTab, .newWindow, .slide]
        )
        #expect(
            SidebarContextMenu.openElsewhereEntries.map(\.titleKey) == [
                "sidebar.context.openInNewTab",
                "sidebar.context.openInNewWindow",
                "sidebar.context.openInSlideMode",
            ]
        )
    }

    /// フォルダー行は一覧を新しいタブ/窓に出す。スライドは文書の窓なので出さない(TASK-930.8)。
    @Test("フォルダー行の「別の場所で開く」はスライドを出さず、ファイル行は 3 項目とも出す")
    func openElsewhereEntriesForFolderOmitSlide() {
        #expect(SidebarContextMenu.openElsewhereEntries(for: .folder).map(\.disposition) == [.newTab, .newWindow])
        #expect(SidebarContextMenu.openElsewhereEntries(for: .file).map(\.disposition) == [.newTab, .newWindow, .slide])
    }

    @Test("relativePathForCopy は baseDirectory(git ルート)を基準に相対パスを返す")
    func relativePathForCopyUsesGitRootBaseDirectory() {
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })
        view.model.pathBase.rootDirectory = URL(fileURLWithPath: "/tmp/FileListViewTests")
        view.model.pathBase.baseDirectory = BaseDirectoryDescriptor(
            gitRoot: URL(fileURLWithPath: "/tmp/repo"),
            workspaceRoot: view.model.pathBase.rootDirectory
        )

        let path = view.model.pathBase.relativePathForCopy(URL(fileURLWithPath: "/tmp/repo/src/a.swift"))

        #expect(path == "src/a.swift")
    }

    @Test("relativePathForCopy は baseDirectory 未解決なら rootDirectory を基準にする")
    func relativePathForCopyFallsBackToRootDirectoryWhenBaseDirectoryUnresolved() {
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })
        view.model.pathBase.rootDirectory = URL(fileURLWithPath: "/tmp/FileListViewTests")
        view.model.pathBase.baseDirectory = nil

        let path = view.model.pathBase.relativePathForCopy(URL(fileURLWithPath: "/tmp/FileListViewTests/sub/a.swift"))

        #expect(path == "sub/a.swift")
    }

    // MARK: - List の selection binding 経由の選択(issue #570)

    /// `List` の selection binding が書き戻した選択でも表示が追従することを固定する。
    /// このテストは `commitSelection` から `open(_:with:)` を外すと落ちる——つまり
    /// 「選択は動くが表示が追従しない」を再び作れないようにするための担保。
    @Test("List の binding 経由でファイル行が選ばれたら onSelect が呼ばれる(issue #570)")
    func commitSelectionOpensFileSelectedThroughListBinding() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)
        let view = makeView(entries: fixture.all, selection: fixture.file0.id) { url in
            selected.set(url)
        }

        view.rowActions.commitSelection(fixture.file2.id)

        #expect(view.model.selection == fixture.file2.id)
        #expect(selected.get() == fixture.file2.url)
    }

    /// フォルダー行では開かない。「選択 = 表示中ファイル」が成り立たない正当な状態
    /// (issue #161)を壊さないため。
    @Test("List の binding 経由でフォルダー行が選ばれても onSelect は呼ばれない")
    func commitSelectionDoesNotOpenFolderSelectedThroughListBinding() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)
        let view = makeView(entries: fixture.all, selection: fixture.file0.id) { url in
            selected.set(url)
        }

        view.rowActions.commitSelection(fixture.folder.id)

        #expect(view.model.selection == fixture.folder.id)
        #expect(selected.get() == nil)
    }

    /// `List` は選択が変わっていなくても書き戻すことがあるため、同値では何もしない。
    @Test("同じ値の書き戻しでは onSelect を呼ばない")
    func commitSelectionIgnoresWriteBackOfSameSelection() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)
        let view = makeView(entries: fixture.all, selection: fixture.file1.id) { url in
            selected.set(url)
        }

        view.rowActions.commitSelection(fixture.file1.id)

        #expect(selected.get() == nil)
    }

    /// selectNext / selectPrevious / downArrow ルーティングの各テストで共通して使う
    /// 標準フィクスチャ(`[file0, folder, file1, file2]`)。
    private struct StandardEntries {
        let file0 = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/file0.mmd"), kind: .file)
        let folder = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/folder"), kind: .folder)
        let file1 = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/file1.mmd"), kind: .file)
        let file2 = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/file2.mmd"), kind: .file)

        var all: [FileListEntry] {
            [file0, folder, file1, file2]
        }
    }

    @Test("selectNext で次のファイルへ選択が進んだとき onSelect が呼ばれる(回帰テスト)")
    func selectNextMovesToNextFileAndCallsOnSelect() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)

        let view = makeView(
            entries: fixture.all,
            selection: fixture.file1.id
        ) { url in
            selected.set(url)
        }

        let result = view.selectNext(in: view.model.listSnapshot)

        #expect(result == .handled)
        #expect(view.model.selection == fixture.file2.id)
        #expect(selected.get() == fixture.file2.url)
    }

    @Test("selectPrevious で前のファイルへ選択が戻ったとき onSelect が呼ばれる")
    func selectPreviousMovesToPreviousFileAndCallsOnSelect() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)

        let view = makeView(
            entries: fixture.all,
            selection: fixture.file2.id
        ) { url in
            selected.set(url)
        }

        let result = view.selectPrevious(in: view.model.listSnapshot)

        #expect(result == .handled)
        #expect(view.model.selection == fixture.file1.id)
        #expect(selected.get() == fixture.file1.url)
    }

    @Test("フォルダー一覧の表示中に先頭行がハイライトされていれば、そこから矢印キー操作を続けられる")
    func keyboardNavigationStartsFromTheDescendHighlight() {
        // 選択はあるが本文は一覧、という状態(TASK-310 AC#3 の名残。フォルダーに入った直後は
        // もう選択を付けないが、利用者が選んだ後の同じ状態はある)。↓ で 2 行目へ進めること。
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)
        let view = makeView(entries: fixture.all, selection: nil) { url in selected.set(url) }
        view.model.selection = view.model.listSnapshot.firstSelectable?.url
        #expect(view.model.selection == fixture.file0.id)

        let result = view.selectNext(in: view.model.listSnapshot)

        #expect(result == .handled)
        #expect(view.model.selection == fixture.folder.id)
        // 移った先はフォルダーなので開かない。本文にはそのフォルダーの一覧を出すよう窓へ伝える。
        #expect(selected.get() == nil)
        #expect((view.delegate as? FileListViewDelegateSpy)?.selectedFolders == [fixture.folder.url])
    }

    @Test("選択が nil の状態で selectNext を呼ぶと先頭エントリが選択され onSelect が呼ばれる")
    func selectNextFromNilSelectionSelectsFirstEntryAndCallsOnSelect() {
        let firstFile = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/first.mmd"), kind: .file)
        let secondFile = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/second.mmd"), kind: .file)
        let selected = LockedBox<URL?>(nil)

        let view = makeView(
            entries: [firstFile, secondFile],
            selection: nil
        ) { url in
            selected.set(url)
        }

        let result = view.selectNext(in: view.model.listSnapshot)

        #expect(result == .handled)
        #expect(view.model.selection == firstFile.id)
        #expect(selected.get() == firstFile.url)
    }

    @Test("downArrow キーで次のファイルへ選択が進み onSelect が呼ばれる(キー操作経路全体の回帰テスト)")
    func downArrowRoutesToSelectNextAndCallsOnSelect() {
        let fixture = StandardEntries()
        let selected = LockedBox<URL?>(nil)

        let view = makeView(
            entries: fixture.all,
            selection: fixture.file1.id
        ) { url in
            selected.set(url)
        }

        let result = view.handleKey(.downArrow)

        #expect(result == .handled)
        #expect(view.model.selection == fixture.file2.id)
        #expect(selected.get() == fixture.file2.url)
    }

    @Test("選択先エントリがフォルダの場合は onSelect が呼ばれない")
    func selectNextIntoFolderDoesNotCallOnSelect() {
        let file0 = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/file0.mmd"), kind: .file)
        let folder = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/folder"), kind: .folder)
        let selected = LockedBox<URL?>(nil)

        let view = makeView(
            entries: [file0, folder],
            selection: file0.id
        ) { url in
            selected.set(url)
        }

        let result = view.selectNext(in: view.model.listSnapshot)

        #expect(result == .handled)
        #expect(view.model.selection == folder.id)
        #expect(selected.get() == nil)
    }

    // MARK: - 開閉三角のクリック（TASK-472）

    /// 三角の中心あたりの座標。行の左端(パディングを含む)から測る。
    private func disclosureCenterX(depth: Int) -> CGFloat {
        SidebarRowIndent.rowHorizontalPadding
            + SidebarRowIndent.leadingInset(forDepth: depth)
            + SidebarRowIndent.disclosureWidth / 2
    }

    @Test("三角の上のクリックは開閉のトグルになる")
    func clickOnDisclosureTogglesExpansion() {
        let base = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/dir"), kind: .folder)
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })

        let collapsed = base.disclosing(.collapsed)
        #expect(view.disclosureAction(for: collapsed, atX: disclosureCenterX(depth: 0)) == .expand)

        let expanded = base.disclosing(.expanded)
        #expect(view.disclosureAction(for: expanded, atX: disclosureCenterX(depth: 0)) == .collapse)
    }

    /// 三角より右(行の名前の側)は行本体のクリックのまま。ここが nil でないと、
    /// フォルダ行をどこで押しても開閉してしまい選択できなくなる。
    @Test("三角より右のクリックは行本体のクリックのまま")
    func clickOutsideDisclosureIsRowClick() {
        let entry = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/dir"), kind: .folder)
            .disclosing(.collapsed)
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })

        #expect(view.disclosureAction(for: entry, atX: disclosureCenterX(depth: 0) + 40) == nil)
    }

    /// ドリルダウン表示とプレビュー内のフォルダー一覧には三角が無く、同じ位置は
    /// 行本体の一部でしかない。座標だけで決めると、ここで誤って開閉が走る。
    @Test("三角の無い行では、三角の位置をクリックしても開閉しない")
    func clickAtDisclosurePositionDoesNothingWithoutDisclosure() {
        let folder = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/dir"), kind: .folder)
        let file = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/a.mmd"), kind: .file)
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })

        #expect(view.disclosureAction(for: folder, atX: disclosureCenterX(depth: 0)) == nil)
        #expect(view.disclosureAction(for: file, atX: disclosureCenterX(depth: 0)) == nil)
    }

    /// 深い行の三角はインデントぶん右にある。行の depth を見ずに固定位置で
    /// 判定していると、深い行では名前の上を押して開閉が走る。
    @Test("深い行では三角の位置が depth に追随する")
    func disclosureHitAreaFollowsDepth() {
        let entry = FileListEntry(url: URL(fileURLWithPath: "/tmp/FileListViewTests/dir"), kind: .folder)
            .disclosing(.collapsed)
            .indented(to: 2)
        let view = makeView(entries: [], selection: nil, onSelect: { _ in })

        #expect(view.disclosureAction(for: entry, atX: disclosureCenterX(depth: 2)) == .expand)
        #expect(view.disclosureAction(for: entry, atX: disclosureCenterX(depth: 0)) == nil)
    }
}
