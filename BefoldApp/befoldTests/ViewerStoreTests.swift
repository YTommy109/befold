@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ファイルを開く・別ファイルへ切り替える基本フローと、表示設定の既定値・永続化を検証する。
/// モックとヘルパーは ViewerStoreTestSupport.swift を参照。
@Suite
@MainActor
struct ViewerStoreTests {
    @Test(arguments: [
        ("test.mmd", "graph TD; A-->B", FileType.mmd),
        ("test.md", "# Hello", FileType.markdown),
    ])
    func openFileByType(filename: String, content: String, expectedType: FileType) async {
        let file = URL(fileURLWithPath: "/files/\(filename)")
        let reader = InMemoryFileReader()
        reader.setFile(content, at: file)

        let store = makeSource(reader: reader)
        await openAndLoad(store, file)

        #expect(store.contentState.content == content)
        #expect(store.contentState.fileType == expectedType)
        #expect(store.contentState.filePath == file)

        store.close()
    }

    @Test
    func openEmptyFile() async {
        let file = URL(fileURLWithPath: "/files/empty.mmd")
        let reader = InMemoryFileReader()
        reader.setFile("", at: file)

        let store = makeSource(reader: reader)
        await openAndLoad(store, file)

        #expect(store.contentState.content == "")

        store.close()
    }

    @Test
    func reopenDifferentFile() async {
        let file1 = URL(fileURLWithPath: "/files/first.mmd")
        let file2 = URL(fileURLWithPath: "/files/second.md")
        let reader = InMemoryFileReader()
        reader.setFile("graph TD; A-->B", at: file1)
        reader.setFile("# Second", at: file2)

        let store = makeSource(reader: reader)
        await openAndLoad(store, file1)
        #expect(store.contentState.content == "graph TD; A-->B")
        #expect(store.contentState.fileType == .mmd)

        await openAndLoad(store, file2)

        #expect(store.contentState.content == "# Second")
        #expect(store.contentState.fileType == .markdown)
        #expect(store.contentState.filePath == file2)

        store.close()
    }

    @Test
    func openFileStopsPreviousWatcher() {
        let file1 = URL(fileURLWithPath: "/files/a.mmd")
        let reader = InMemoryFileReader()
        reader.setFile("A", at: file1)
        reader.setFile("B", at: URL(fileURLWithPath: "/files/b.mmd"))

        nonisolated(unsafe) var stopCount = 0
        let store = DocumentSource(watcherFactory: { _, _, _, _ in
            StopCountingWatcher { stopCount += 1 }
        }, fileReader: reader)

        store.openFile(file1, documentID: 1)
        #expect(stopCount == 0)

        let file2 = URL(fileURLWithPath: "/files/b.mmd")
        store.openFile(file2, documentID: 1)
        #expect(stopCount == 1)

        store.close()
    }

    @Test("close で監視が止まる")
    func closeStopsWatcher() {
        let file = URL(fileURLWithPath: "/files/a.mmd")
        let reader = InMemoryFileReader()
        reader.setFile("A", at: file)

        nonisolated(unsafe) var stopCount = 0
        let store = DocumentSource(watcherFactory: { _, _, _, _ in
            StopCountingWatcher { stopCount += 1 }
        }, fileReader: reader)

        store.openFile(file, documentID: 1)
        #expect(stopCount == 0)

        store.close()
        #expect(stopCount == 1)
    }

    @Test("showLineNumbers のデフォルトは false")
    func showLineNumbersDefaultsToFalse() {
        let store = ViewerStore(lineNumbers: lineNumbersBinding(), contentState: ViewerContentState())
        #expect(!store.showLineNumbers)
    }

    @Test("showLineNumbers のトグルが永続化される")
    func showLineNumbersPersisted() {
        let storage = InMemoryKeyValueStorage()
        let store = ViewerStore(lineNumbers: lineNumbersBinding(storage), contentState: ViewerContentState())

        store.showLineNumbers = true
        #expect(storage.value(SettingKeys.showLineNumbers) == true)

        store.showLineNumbers = false
        #expect(storage.value(SettingKeys.showLineNumbers) == false)
    }

    @Test("10MB 以下のファイルは isTruncated = false")
    func normalFileIsNotTruncated() async {
        let file = URL(fileURLWithPath: "/files/small.md")
        let reader = InMemoryFileReader()
        reader.setFile("# Hello", at: file)

        let store = makeSource(reader: reader)
        await openAndLoad(store, file)

        #expect(!store.contentState.isTruncated)
        #expect(!store.contentState.isRejected)

        store.close()
    }
}
