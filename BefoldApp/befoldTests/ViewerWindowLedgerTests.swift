import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// 窓の台帳は窓の配列 1 本で、パスを鍵にしない(TASK-947.1)。鍵を持つと、ファイル切替・
/// リネームのたびに付け替えが要り、文書の無い窓に文書が入るたびに載せ替えも要る。
@Suite
@MainActor
struct ViewerWindowLedgerTests {
    private let first = URL(fileURLWithPath: "/mock/folder/first.md")
    private let second = URL(fileURLWithPath: "/mock/folder/second.md")

    @Test("文書の窓と文書の無い窓が 1 本の配列に開いた順で載り、ファイル切替で並びも中身も変わらない")
    func ledgerIsOneArrayUntouchedBySwitch() throws {
        let fixture = MockedViewerWindowManager(files: [first, second])
        defer { fixture.closeAll() }
        let document = try #require(fixture.manager.openViewer(for: first))
        let blank = fixture.manager.documentless.open(relativeTo: document.window)
        defer { blank.close() }

        // 型の固定: 台帳を辞書へ戻すとここがコンパイルできなくなる。
        let ledger: [ViewerWindowController] = fixture.manager.controllers
        #expect(ledger.map(ObjectIdentifier.init) == [document, blank].map(ObjectIdentifier.init))

        #expect(blank.performFileSwitch(to: second).isSwitched)
        #expect(document.performFileSwitch(to: second).isSwitched)

        let afterSwitch: [ViewerWindowController] = fixture.manager.controllers
        #expect(afterSwitch.map(ObjectIdentifier.init) == ledger.map(ObjectIdentifier.init))
        #expect(fixture.manager.controllers(showing: first).isEmpty)
        #expect(fixture.manager.controllers(showing: second).map(ObjectIdentifier.init)
            == [document, blank].map(ObjectIdentifier.init))
    }
}
