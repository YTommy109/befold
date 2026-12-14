@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 窓の生存期間だけのファイル単位の記憶（スクロール位置・表示モード）を検証する。
@MainActor
struct WindowPresentationMemoryTests {
    private let markdown = URL(fileURLWithPath: "/mock/note.md")
    private let other = URL(fileURLWithPath: "/mock/other.md")
    private let image = URL(fileURLWithPath: "/mock/photo.png")

    @Test("記憶が無ければ先頭(0)とレンダリング表示")
    func defaultsToTopAndRendered() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        #expect(memory.scrollPosition(for: markdown, mode: .rendered) == 0)
        #expect(memory.scrollPosition(for: markdown, mode: .source) == 0)
        #expect(memory.displayMode(for: markdown) == .rendered)
    }

    @Test("スクロール位置が往復する")
    func roundTripsScrollPosition() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        memory.setScrollPosition(120, for: markdown, mode: .rendered)

        #expect(memory.scrollPosition(for: markdown, mode: .rendered) == 120)
    }

    /// レンダリング表示とソース表示は DOM 構造が異なり位置に連続性がない。
    @Test("スクロール位置はモードごとに独立している")
    func keepsScrollPositionPerMode() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        memory.setScrollPosition(120, for: markdown, mode: .rendered)
        memory.setScrollPosition(340, for: markdown, mode: .source)

        #expect(memory.scrollPosition(for: markdown, mode: .rendered) == 120)
        #expect(memory.scrollPosition(for: markdown, mode: .source) == 340)
    }

    @Test("スクロール位置と表示モードはファイルごとに独立している")
    func keepsStatePerFile() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        memory.setScrollPosition(120, for: markdown, mode: .rendered)
        memory.setSourceSide(true, for: markdown)

        #expect(memory.scrollPosition(for: other, mode: .rendered) == 0)
        #expect(memory.displayMode(for: other) == .rendered)
    }

    /// 側(ファイルごと)と差分の有無(窓に 1 つ)の 4 通りの組が、4 値のモードとして読める。
    @Test("側と差分の有無の組が表示モードとして往復する", arguments: ViewerDisplayMode.allCases)
    func roundTripsAllModes(mode: ViewerDisplayMode) {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        memory.setSourceSide(mode.isSourceMode, for: markdown)
        memory.showsDiff = mode.showsDiff

        #expect(memory.displayMode(for: markdown) == mode)
    }

    /// 降格規則は `ViewerDisplayMode.supported(for:)` に閉じており、記憶は書き換えない。
    @Test("復元時は成立しないモードを降格するが、記憶そのものは書き換えない")
    func demotesOnRestoreWithoutRewriting() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())

        memory.setSourceSide(true, for: image)

        #expect(memory.restoredDisplayMode(for: image) == .rendered)
        #expect(memory.displayMode(for: image) == .source)
    }

    /// TASK-941: 差分の有無は窓に 1 つ、側(レンダリング / ソース)はファイルごと。
    @Test("差分の有無は別ファイルへ持ち越し、側はファイルごとに保つ")
    func keepsDiffPerWindowAndSidePerFile() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())
        memory.setSourceSide(true, for: other)

        memory.showsDiff = true
        #expect(memory.displayMode(for: other) == .diff)
        #expect(memory.displayMode(for: markdown) == .renderedDiff)

        memory.showsDiff = false
        #expect(memory.displayMode(for: other) == .source)
        #expect(memory.displayMode(for: markdown) == .rendered)
    }

    /// 差分を描けない種別へ移っても、降格は記憶を書き換えないので窓の差分オンは残る。
    @Test("差分を描けない種別の降格を挟んでも、窓の差分オンは残る")
    func keepsDiffAcrossFileTypeThatCannotShowIt() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())
        memory.showsDiff = true

        #expect(memory.restoredDisplayMode(for: image) == .rendered)
        #expect(memory.restoredDisplayMode(for: other) == .renderedDiff)
    }

    @Test("rename は記録の URL を書き換えるだけで、記憶が新パスから引ける")
    func renameMovesRecordURL() {
        let documents = WindowDocuments()
        let memory = WindowPresentationMemory(documents: documents)
        let renamed = URL(fileURLWithPath: "/mock/renamed.md")
        memory.setScrollPosition(120, for: markdown, mode: .rendered)
        memory.setScrollPosition(340, for: markdown, mode: .source)
        memory.setSourceSide(true, for: markdown)
        memory.setRotation(90, for: markdown)

        documents.rename(from: markdown, to: renamed)

        #expect(memory.scrollPosition(for: renamed, mode: .rendered) == 120)
        #expect(memory.scrollPosition(for: renamed, mode: .source) == 340)
        #expect(memory.displayMode(for: renamed) == .source)
        #expect(memory.rotation(for: renamed) == 90)
        // 旧パスの記憶は残さない。
        #expect(memory.scrollPosition(for: markdown, mode: .rendered) == 0)
        #expect(memory.displayMode(for: markdown) == .rendered)
    }

    /// 上書きのリネーム(同じ窓で前に見たファイルの位置へ移す)では、移した文書の記憶が勝つ。
    /// かつてのパスの表は値の種類ごとに上書きしていたので、移した側に値の無い種類だけは
    /// 移し先の古い値が残った。記録単位では移し先の記録ごと外す(TASK-947.2)。
    @Test("上書きのリネームでは、移した文書の記録が残り、移し先の古い記録は外れる")
    func renameOntoVisitedPathKeepsMovedRecord() {
        let documents = WindowDocuments()
        let memory = WindowPresentationMemory(documents: documents)
        let target = URL(fileURLWithPath: "/mock/target.md")
        memory.setScrollPosition(10, for: target, mode: .rendered)
        memory.setRotation(180, for: target)
        memory.setScrollPosition(55, for: markdown, mode: .rendered)
        let moved = documents.record(for: markdown)

        documents.rename(from: markdown, to: target)

        #expect(documents.record(for: target) === moved)
        #expect(memory.scrollPosition(for: target, mode: .rendered) == 55)
        #expect(memory.rotation(for: target) == 0)
    }

    /// 照合の正規化は永続側(`PathKeyedDictionary`)と同じ規約でなければならない。
    /// 永続側の symlink テストは揮発側を守らないので、こちらにも置く。
    @Test("シンボリックリンク経由でも同一ファイルとして扱う")
    func resolvesSymlinkToSamePath() throws {
        let memory = WindowPresentationMemory(documents: WindowDocuments())
        let tmp = try TempDir(prefix: "WindowPresentationMemoryTests")
        defer { withExtendedLifetime(tmp) {} }
        let (real, link) = try tmp.symlinkedFile()

        memory.setScrollPosition(120, for: link, mode: .rendered)
        memory.setSourceSide(true, for: link)

        #expect(memory.scrollPosition(for: real, mode: .rendered) == 120)
        #expect(memory.displayMode(for: real) == .source)
    }

    /// **揮発であることのトリップワイヤ。** 新しいインスタンスは常に空から始まる。
    /// `UserDefaults` を触る stored property が生えたらここが落ちる。
    @Test("新しいインスタンスは何も覚えていない")
    func startsEmpty() {
        WindowPresentationMemory(documents: WindowDocuments()).setScrollPosition(120, for: markdown, mode: .rendered)
        let previous = WindowPresentationMemory(documents: WindowDocuments())
        previous.setSourceSide(true, for: markdown)
        previous.showsDiff = true

        let fresh = WindowPresentationMemory(documents: WindowDocuments())
        #expect(fresh.scrollPosition(for: markdown, mode: .rendered) == 0)
        #expect(fresh.displayMode(for: markdown) == .rendered)
    }
}
