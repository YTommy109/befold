import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 窓の生存期間だけの記憶は文書の記録を参照するので、リネームで移す処理が要らない(TASK-947.2)。
/// リネームは本番と同じく監視の通知から起こす(`ViewerWindowControllerFixture.simulateRename(to:)`)。
@Suite
@MainActor
struct DocumentRecordRenameTests {
    private let swiftFile = URL(fileURLWithPath: "/mock/first.swift")
    private let mermaid = URL(fileURLWithPath: "/mock/chart.mmd")
    private let renamed = URL(fileURLWithPath: "/mock/moved/chart.mmd")

    /// 差分を片側(ソース)でしか描けない Mermaid では、⌘U の戻り先の記憶が無いと
    /// 「差分 → ⌘U → ⌘U」が差分へ戻らない。パスで覚えていた頃はリネームで記憶が外れた。
    @Test("差分から ⌘U で離れた後にリネームされても、次の ⌘U で差分へ戻る")
    func sourceToggleReturnSurvivesRename() {
        let fixture = ViewerWindowControllerFixture(file: swiftFile, extraFiles: [mermaid, renamed])
        let controller = fixture.controller
        defer { fixture.close() }
        controller.documentPresenter.toggleDiff()
        controller.switchFile(to: mermaid)
        #expect(controller.store.displayMode == .diff)
        controller.toggleSourceView(nil)
        #expect(controller.store.displayMode == .rendered)

        fixture.simulateRename(to: renamed)
        #expect(controller.fileURL == renamed)

        controller.toggleSourceView(nil)
        #expect(controller.store.displayMode == .diff)
    }

    @Test("リネームの後、窓の文書の記録の URL は store の URL と一致する")
    func recordURLMatchesStoreAfterRename() {
        let fixture = ViewerWindowControllerFixture(file: mermaid, extraFiles: [renamed])
        let controller = fixture.controller
        defer { fixture.close() }
        controller.documentPresenter.recordScrollPosition(42, for: mermaid, mode: .rendered)
        let record = controller.documentPresenter.documents.record(for: mermaid)

        fixture.simulateRename(to: renamed)

        let currentURL = controller.source.requestedURL
        #expect(currentURL?.normalizedPathKey == renamed.normalizedPathKey)
        #expect(record?.url.normalizedPathKey == currentURL?.normalizedPathKey)
        #expect(controller.documentPresenter.documents.record(for: renamed) === record)
        #expect(controller.documentPresenter.presentationMemory.scrollPosition(for: renamed, mode: .rendered) == 42)
    }

    @Test("リネームした文書へ履歴で戻ると、新しいパスへ切り替わる")
    func historyReturnsToRenamedPath() {
        let fixture = ViewerWindowControllerFixture(file: mermaid, extraFiles: [swiftFile, renamed])
        let controller = fixture.controller
        defer { fixture.close() }
        controller.sidebar.recordHistory()
        controller.switchFile(to: swiftFile)
        controller.sidebar.recordHistory()
        controller.switchFile(to: mermaid)
        fixture.simulateRename(to: renamed)
        controller.switchFile(to: swiftFile)

        let entry = controller.sidebar.navigationHistory.entries.first
        #expect(entry?.file?.url.normalizedPathKey == renamed.normalizedPathKey)
        #expect(entry?.selectionURL?.normalizedPathKey == renamed.normalizedPathKey)
    }

    /// 描画は本文の文書 ID で同じ文書かを判定する(TASK-947.3)。ID がリネームで変わると、
    /// リネーム後の再描画が切替扱いになり、スクロール位置が保存値へ巻き戻る(TASK-401)。
    @Test("本文の文書 ID はリネームの着地で変わらず、切替の着地で切替先の記録の ID になる")
    func landedDocumentIDFollowsRecord() async {
        let fixture = ViewerWindowControllerFixture(file: mermaid, extraFiles: [renamed, swiftFile])
        let controller = fixture.controller
        defer { fixture.close() }
        let documents = controller.documentPresenter.documents
        await awaitLoad(controller.source)
        let original = controller.store.contentState.documentID
        #expect(original != nil)
        #expect(original == documents.record(for: mermaid)?.documentID)

        fixture.simulateRename(to: renamed)
        await awaitLoad(controller.source)
        #expect(controller.store.contentState.filePath?.normalizedPathKey == renamed.normalizedPathKey)
        #expect(controller.store.contentState.documentID == original)
        #expect(documents.record(for: renamed)?.documentID == original)

        controller.switchFile(to: swiftFile)
        await awaitLoad(controller.source)
        #expect(controller.store.contentState.documentID == documents.record(for: swiftFile)?.documentID)
        #expect(controller.store.contentState.documentID != original)
    }
}
