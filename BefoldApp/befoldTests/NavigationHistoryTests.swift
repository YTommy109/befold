@testable import befold
import Foundation
import Testing

@Suite
@MainActor
struct NavigationHistoryTests {
    private let dir = URL(fileURLWithPath: "/files")
    /// 窓の文書の記録。履歴は文書をパスではなくこの記録で指す(TASK-947.2)。
    private let documents = WindowDocuments()

    private func entry(_ name: String) -> HistoryEntry {
        fileEntry(dir.appendingPathComponent(name), in: dir)
    }

    private func fileEntry(_ file: URL, in directory: URL) -> HistoryEntry {
        HistoryEntry(directory: directory, file: documents.recordCreating(for: file), presentation: .file)
    }

    @Test("push で履歴が積まれ現在地が末尾になる")
    func pushAppendsAndAdvances() {
        let history = NavigationHistory()
        #expect(history.canGoBack == false)

        history.push(entry("a.mmd"))
        history.push(entry("b.mmd"))

        #expect(history.entries.count == 2)
        #expect(history.currentIndex == 1)
        #expect(history.canGoBack == true)
        #expect(history.canGoForward == false)
    }

    @Test("同一スナップショットの連続 push は無視される")
    func duplicatePushIsIgnored() {
        let history = NavigationHistory()
        history.push(entry("a.mmd"))
        history.push(entry("a.mmd"))

        #expect(history.entries.count == 1)
        #expect(history.currentIndex == 0)
    }

    @Test("move(by:) で戻り currentIndex とエントリが変わる")
    func moveBackReturnsEntry() {
        let history = NavigationHistory()
        history.push(entry("a.mmd"))
        history.push(entry("b.mmd"))

        let moved = history.move(by: -1)

        #expect(moved == entry("a.mmd"))
        #expect(history.currentIndex == 0)
        #expect(history.canGoForward == true)
    }

    @Test("範囲外の move は nil を返し現在地を変えない")
    func moveOutOfBoundsReturnsNil() {
        let history = NavigationHistory()
        history.push(entry("a.mmd"))

        #expect(history.move(by: -1) == nil)
        #expect(history.currentIndex == 0)
        #expect(history.move(by: 5) == nil)
        #expect(history.currentIndex == 0)
    }

    @Test("戻った後の新規 push で進む履歴が破棄される")
    func pushTruncatesForwardHistory() {
        let history = NavigationHistory()
        history.push(entry("a.mmd"))
        history.push(entry("b.mmd"))
        history.push(entry("c.mmd"))
        _ = history.move(by: -2) // -> a

        history.push(entry("d.mmd"))

        #expect(history.entries.map(\.file?.url.lastPathComponent) == ["a.mmd", "d.mmd"])
        #expect(history.currentIndex == 1)
        #expect(history.canGoForward == false)
    }

    @Test("backEntries は新しい順、forwardEntries は近い順")
    func backAndForwardEntriesOrdering() {
        let history = NavigationHistory()
        history.push(entry("a.mmd"))
        history.push(entry("b.mmd"))
        history.push(entry("c.mmd"))
        _ = history.move(by: -1) // 現在 b（a<-b->c）

        #expect(history.backEntries().map(\.file?.url.lastPathComponent) == ["a.mmd"])
        #expect(history.forwardEntries().map(\.file?.url.lastPathComponent) == ["c.mmd"])
    }

    @Test("リネームは文書の記録の URL を変えるだけで、履歴のエントリが新しいパスを指す")
    func renameIsSeenThroughDocumentRecord() {
        let history = NavigationHistory()
        history.push(entry("old.mmd"))
        history.push(entry("b.mmd"))

        documents.rename(from: dir.appendingPathComponent("old.mmd"), to: dir.appendingPathComponent("new.mmd"))

        #expect(history.entries[0].file?.url.lastPathComponent == "new.mmd")
        #expect(history.entries[0].selectionURL?.lastPathComponent == "new.mmd")
        #expect(history.entries[1].file?.url.lastPathComponent == "b.mmd")
    }

    @Test("移動で隣り合うエントリが同じ表示になったら、戻るはその段を飛ばす")
    func moveSkipsEntriesThatBecameIdentical() {
        let history = NavigationHistory()
        let sub = URL(fileURLWithPath: "/proj/sub")
        let parent = URL(fileURLWithPath: "/proj")
        let first = URL(fileURLWithPath: "/proj/first.mmd")
        let oldFile = sub.appendingPathComponent("old.mmd")
        history.push(fileEntry(first, in: parent))
        history.push(fileEntry(oldFile, in: sub))
        history.push(fileEntry(oldFile, in: parent))

        documents.rename(from: oldFile, to: parent.appendingPathComponent("old.mmd"))

        #expect(history.entries[1] == history.entries[2])
        #expect(history.move(by: -1)?.file?.url.lastPathComponent == "first.mmd")
        #expect(history.currentIndex == 0)
    }

    @Test("文書の親として記録したディレクトリは、別ディレクトリへの移動に付いていく")
    func documentParentDirectoryFollowsCrossDirectoryMove() {
        let history = NavigationHistory()
        let oldDir = URL(fileURLWithPath: "/old")
        let newDir = URL(fileURLWithPath: "/new")
        let elsewhere = URL(fileURLWithPath: "/elsewhere")
        let oldFile = oldDir.appendingPathComponent("a.mmd")
        history.push(fileEntry(oldFile, in: oldDir))
        history.push(fileEntry(oldFile, in: elsewhere))
        history.push(fileEntry(oldDir.appendingPathComponent("b.mmd"), in: oldDir))

        documents.rename(from: oldFile, to: newDir.appendingPathComponent("a.mmd"))

        #expect(history.entries[0].directory.path == "/new")
        #expect(history.entries[1].directory.path == "/elsewhere")
        #expect(history.entries[2].directory.path == "/old")
        #expect(history.entries[2].file?.url.lastPathComponent == "b.mmd")
    }
}
