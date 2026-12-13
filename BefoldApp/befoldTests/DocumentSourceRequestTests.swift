import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 要求中の URL の置き場は `DocumentSource.requestedURL` 1 つ(TASK-947.4)。
/// 窓の文書の記録(`WindowDocuments`)とずれないことと、提示状態(`ViewerStore`)と
/// 読み込みが同じ表示状態を共有することを見る。切替で前のファイルの差分が残らないことは、
/// 差分表示中の切替を測る `ViewerWindowControllerDiffPendingTests` が見る。
@Suite
@MainActor
struct DocumentSourceRequestTests {
    private let first = URL(fileURLWithPath: "/mock/first.swift")
    private let second = URL(fileURLWithPath: "/mock/second.swift")
    private let renamed = URL(fileURLWithPath: "/mock/moved/first.swift")

    /// 要求中の文書 ID が指す記録の URL が、要求中の URL と同じであること。
    private func expectRequestMatchesRecord(
        _ controller: ViewerWindowController, _ expected: URL, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let source = controller.source
        let record = source.requestedDocumentID.flatMap { controller.documentPresenter.documents.record(withID: $0) }
        #expect(source.requestedURL?.normalizedPathKey == expected.normalizedPathKey, sourceLocation: sourceLocation)
        #expect(record?.url.normalizedPathKey == expected.normalizedPathKey, sourceLocation: sourceLocation)
    }

    @Test("着地前のリネームの後も、要求中の URL と記録の URL は一致する")
    func requestMatchesRecordAfterRenameBeforeLanding() async {
        let fixture = ViewerWindowControllerFixture(file: first, extraFiles: [renamed])
        defer { fixture.close() }
        fixture.simulateRename(to: renamed)
        expectRequestMatchesRecord(fixture.controller, renamed)
        await awaitLoad(fixture.controller.source)
        expectRequestMatchesRecord(fixture.controller, renamed)
    }

    @Test("着地後のリネームの後も、要求中の URL と記録の URL は一致する")
    func requestMatchesRecordAfterRenameAfterLanding() async {
        let fixture = ViewerWindowControllerFixture(file: first, extraFiles: [renamed])
        defer { fixture.close() }
        await awaitLoad(fixture.controller.source)
        fixture.simulateRename(to: renamed)
        expectRequestMatchesRecord(fixture.controller, renamed)
    }

    @Test("ファイル切替の後、要求中の URL と記録の URL は一致する")
    func requestMatchesRecordAfterSwitch() {
        let fixture = ViewerWindowControllerFixture(file: first, extraFiles: [second])
        defer { fixture.close() }
        fixture.controller.switchFile(to: second)
        expectRequestMatchesRecord(fixture.controller, second)
    }

    /// 訪問済みのパスへリネームされても、要求中の ID はリネームした文書の記録を指し続ける
    /// (同じパスの古い記録へ取り違えない)。
    @Test("訪問済みのパスへのリネームの後も、要求中の URL と記録の URL は一致する")
    func requestMatchesRecordAfterRenameOntoVisitedPath() {
        let fixture = ViewerWindowControllerFixture(file: first, extraFiles: [second])
        defer { fixture.close() }
        let controller = fixture.controller
        controller.switchFile(to: second)
        let movedID = controller.source.requestedDocumentID
        fixture.simulateRename(to: first)
        #expect(controller.source.requestedDocumentID == movedID)
        expectRequestMatchesRecord(controller, first)
    }

    @Test("提示状態と読み込みは同じ表示状態を共有する")
    func storeAndSourceShareContentState() {
        let fixture = ViewerWindowControllerFixture(file: first)
        defer { fixture.close() }
        #expect(fixture.controller.store.contentState === fixture.controller.source.contentState)
    }
}
