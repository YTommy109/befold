@testable import befold
import Foundation
import Testing

/// ⌘U の戻り先の照合規則。使えない記憶(別ファイル・同じ側・選べないモード)は nil を返し、
/// 呼び出し側は ⌘1 / ⌘2 と同じ規則へ落ちる。
@Suite
@MainActor
struct SourceToggleReturnTests {
    private let documents = WindowDocuments()
    private let selectAll: (ViewerDisplayMode) -> Bool = { _ in true }

    private func remembering(_ mode: ViewerDisplayMode, for url: URL) -> SourceToggleReturn {
        var memory = SourceToggleReturn()
        memory.remember(documents.recordCreating(for: url), mode: mode)
        return memory
    }

    @Test("同じ文書で反対側へ戻るときは、離れたモードを返す")
    func returnsRememberedModeForSameDocument() {
        let url = URL(fileURLWithPath: "/mock/a.mmd")
        let memory = remembering(.diff, for: url)
        let target = memory.target(toSource: true, current: documents.record(for: url), canSelect: selectAll)
        #expect(target == .diff)
    }

    @Test("別の文書の記憶は使わない")
    func ignoresOtherDocument() {
        let memory = remembering(.diff, for: URL(fileURLWithPath: "/mock/a.mmd"))
        let other = documents.recordCreating(for: URL(fileURLWithPath: "/mock/b.mmd"))
        #expect(memory.target(toSource: true, current: other, canSelect: selectAll) == nil)
    }

    @Test("同じ側への移動では使わない")
    func ignoresSameSide() {
        let url = URL(fileURLWithPath: "/mock/a.mmd")
        let memory = remembering(.diff, for: url)
        #expect(memory.target(toSource: false, current: documents.record(for: url), canSelect: selectAll) == nil)
    }

    @Test("いま選べないモードは使わない")
    func ignoresUnselectableMode() {
        let url = URL(fileURLWithPath: "/mock/a.mmd")
        let memory = remembering(.diff, for: url)
        let target = memory.target(toSource: true, current: documents.record(for: url)) { $0 != .diff }
        #expect(target == nil)
    }

    @Test("捨てた後は使わない")
    func forgetClearsMemory() {
        let url = URL(fileURLWithPath: "/mock/a.mmd")
        var memory = remembering(.diff, for: url)
        memory.forget()
        #expect(memory.target(toSource: true, current: documents.record(for: url), canSelect: selectAll) == nil)
    }
}
