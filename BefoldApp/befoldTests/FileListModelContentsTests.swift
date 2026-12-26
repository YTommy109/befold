@testable import befold
import Foundation
import Testing

/// サイドバーの一覧・git 状態・展開済みの行を観測対象へ書く口が `FileListModel.commit` の
/// 代入 1 本であることを固定する(TASK-947.6)。
///
/// `contents` は `private(set)` なので型の外からは書けない。型の中で属性ごとの書き込みや
/// 別の代入を足すと、同じ契機で変わる値(一覧と保留中の git 状態の昇格)が別々の
/// 書き込みに戻る。それをソースの代入の数で止める。
@Suite
struct FileListModelContentsTests {
    private static let source = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // befoldTests
        .deletingLastPathComponent() // BefoldApp
        .appendingPathComponent("befold/Viewer/FileListModel.swift")

    @Test("一覧と git 状態の保存先への書き込みは init と commit だけ")
    func storageIsWrittenOnlyInInitAndCommit() throws {
        let pattern = try Regex(#"^(self\.)?(listing|storedGitStatus)\b[^=]*?(\s=\s|\.(append|remove|insert)\()"#)
        let writes = try String(contentsOf: Self.source, encoding: .utf8)
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.firstMatch(of: pattern) != nil }
        #expect(writes == [
            "listing = next.listing",
            "storedGitStatus = next.gitStatus",
            "listing = Contents.Listing(entries: entries, directory: currentDirectory)",
        ])
    }

    @Test("並び順の値の変更は表示設定の読み手だけを更新し、一覧は行が反映されるまで再評価しない")
    @MainActor
    func sortChangeDoesNotInvalidateVisibleEntries() {
        let directory = URL(fileURLWithPath: "/tmp/sidebar-sort")
        let model = FileListModel(currentDirectory: directory, entries: [], selection: nil)
        let list = Flag()
        let controls = Flag()
        withObservationTracking { _ = model.visibleEntries } onChange: { list.raise() }
        withObservationTracking { _ = model.display.settings } onChange: { controls.raise() }
        model.display.apply(.setSortOrder(.alphabetical))
        #expect(controls.isRaised)
        #expect(!list.isRaised)
        model.display.applyCLIOverride(SidebarDisplayOverrides(sortOrder: .foldersFirst, showHiddenFiles: true))
        #expect(!list.isRaised)
        model.display.apply(.toggleChangedFilesOnly)
        #expect(list.isRaised)
    }

    /// 観測の単位を一覧と git 状態に分けてあることを固定する。1 つにすると、行ごとに git 状態を
    /// 読むバッジが展開のたびに全行で再評価され、一覧の絞り込みも git の着地のたびに走る。
    @Test("一覧の変化は git 状態の読み手を、git 状態の変化は一覧の読み手を汚さない")
    @MainActor
    func listingAndGitStatusAreObservedSeparately() {
        let directory = URL(fileURLWithPath: "/tmp/befold-task-947-6")
        let model = FileListModel(currentDirectory: directory, entries: [], selection: nil)
        let gitReaderFired = Flag()
        withObservationTracking { _ = model.gitStatus } onChange: { gitReaderFired.raise() }
        model.setEntries(
            [FileListEntry(url: directory.appendingPathComponent("a.md"), kind: .file)],
            for: directory,
            didFailEnumeration: false
        )
        #expect(!gitReaderFired.isRaised)

        let listReaderFired = Flag()
        withObservationTracking { _ = model.entries } onChange: { listReaderFired.raise() }
        let status = SidebarGitStatus(
            repositoryRootKey: directory.normalizedPathKey,
            statuses: [:],
            indeterminateRoots: []
        )
        model.applyGitStatus(status, for: directory, sequence: 1)
        #expect(model.gitStatus == status)
        #expect(!listReaderFired.isRaised)
    }

    @Test("表の初期値は選択変更を購読せず、通常の選択の読者だけが通知を受ける")
    @MainActor
    func selectionObservation() {
        let directory = URL(fileURLWithPath: "/tmp/befold-selection-observation")
        let entry = FileListEntry(url: directory.appendingPathComponent("a.txt"), kind: .file)
        let model = FileListModel(currentDirectory: directory, entries: [entry], selection: nil)
        let list = Flag()
        let reader = Flag()
        withObservationTracking { _ = model.selectionState.tableValue } onChange: { list.raise() }
        withObservationTracking { _ = model.selection } onChange: { reader.raise() }
        model.selection = entry.id
        #expect(reader.isRaised)
        #expect(!list.isRaised)
        #expect(model.selectionState.tableValue == entry.id)
    }

    /// `@Observable` のマクロが生成する setter と同じく、同じ値の代入では知らせない。
    /// 冪等な選択の確定(`SidebarPostSwitchSync.confirmSelection` など)が、選択を読むビューを
    /// 再評価させないため(TASK-959)。
    @Test("同じ選択を書き直しても選択の読者へ通知しない")
    @MainActor
    func rewritingSameSelectionDoesNotNotify() {
        let directory = URL(fileURLWithPath: "/tmp/befold-selection-observation")
        let entry = FileListEntry(url: directory.appendingPathComponent("a.txt"), kind: .file)
        let model = FileListModel(currentDirectory: directory, entries: [entry], selection: entry.id)
        let reader = Flag()
        withObservationTracking { _ = model.selection } onChange: { reader.raise() }
        model.selection = entry.id
        #expect(!reader.isRaised)
    }
}

/// `withObservationTracking` の onChange は Sendable なので、発火を参照で受ける。
private final class Flag: @unchecked Sendable {
    private(set) var isRaised = false

    func raise() {
        isRaised = true
    }
}
