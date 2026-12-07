import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ソース表示モードの復元・保持(WindowPresentationMemory 連携)を検証する unit テスト。
/// 表示モードは永続化されず窓の生存期間だけの記憶なので(TASK-565)、事前にストアへ
/// 仕込んで新しい窓を開く形は採れない。同一窓内の往復で検証する。
/// store に InMemoryFileReader + MockFileWatcher を注入する。
/// switchFile の存在ガードが store.fileReader 経由になった(TASK-116.12)ため、
/// 切替経由の復元・保持も InMemoryFileReader でモック化して unit で検証する。
/// コンテンツペインはプレースホルダ(ViewerWindowControllerFixture)のため、
/// WebView に依存する検証はこのスイートに置かない。
@Suite
@MainActor
struct ViewerWindowControllerSourceModeTests {
    /// 実在しない合成パス。InMemoryFileReader にだけ登録する。
    private let file = URL(fileURLWithPath: "/mock/note.md")
    private let file1 = URL(fileURLWithPath: "/mock/first.md")
    private let file2 = URL(fileURLWithPath: "/mock/second.md")

    private func makeController(
        file: URL,
        extraFiles: [URL] = [],
        defaults: UserDefaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests")
    ) -> ViewerWindowController {
        ViewerWindowControllerFixture(
            file: file, extraFiles: extraFiles, contents: "# hi", defaults: defaults
        ).controller
    }

    /// 記憶は窓ごと・アプリの起動限り。同じ defaults を共有していても、別の窓は
    /// 前の窓のソース表示を引き継がない(引き継いだら永続化に戻っている)。
    @Test("新しい窓は、別の窓が選んだソース表示を引き継がない")
    func newWindowStartsRenderedRegardlessOfAnotherWindow() {
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.perWindow")
        let first = makeController(file: file, defaults: defaults)
        first.toggleSourceView(nil)
        #expect(first.isSourceMode)
        first.close()

        let second = makeController(file: file, defaults: defaults)
        defer { second.close() }

        #expect(!second.isSourceMode)
    }

    @Test("switchFile は切替先ファイルの保存済みソース表示モードを復元する")
    func switchFileRestoresSavedSourceModeForTargetFile() {
        let controller = makeController(file: file1, extraFiles: [file2])
        defer { controller.close() }

        controller.toggleSourceView(nil)
        #expect(controller.isSourceMode)

        controller.switchFile(to: file2)
        // file2 は初めて開くファイルなのでレンダリング表示から始まる。
        #expect(!controller.isSourceMode)

        controller.switchFile(to: file1)
        // file1 に戻ると、以前トグルしたソース表示モードが復元される。
        #expect(controller.isSourceMode)
    }

    @Test("switchFile は旧・新ファイルの記憶したソース表示モードを破壊しない")
    func switchFilePreservesRememberedSourceModeForBothFiles() {
        let controller = makeController(file: file1, extraFiles: [file2])
        defer { controller.close() }
        controller.setDisplayMode(.source)

        controller.switchFile(to: file2)

        // 切替はリネームではないため、双方の記憶が独立して保たれる。
        #expect(controller.documentPresenter.restoredDisplayMode(for: file1) == .source)
        #expect(controller.documentPresenter.restoredDisplayMode(for: file2) == .rendered)
    }

    /// TASK-941: 差分のオン・オフは窓単位で保つ(レビューで差分を出したままファイルを渡り歩くため)。
    /// レンダリング/ソースの側はファイル単位のまま。差分を描けない種別(画像)を挟んでも
    /// 窓の差分オンは失われない(降格は記憶を書き換えない)。この粒度が壊れたらここが落ちる。
    @Test("差分のオン・オフは窓単位で保たれ、差分を描けない種別を挟んでも失われない")
    func diffOnOffIsKeptPerWindow() {
        let swift1 = URL(fileURLWithPath: "/mock/first.swift")
        let swift2 = URL(fileURLWithPath: "/mock/second.swift")
        let image = URL(fileURLWithPath: "/mock/photo.png")
        let controller = makeCodeController(file: swift1, extraFiles: [swift2, image])
        defer { controller.close() }

        controller.documentPresenter.toggleDiff()
        controller.switchFile(to: swift2)
        // 初めて開くファイルでも、窓の差分オンを引き継ぐ。
        #expect(controller.store.displayMode == .diff)

        controller.switchFile(to: image)
        // 画像は差分を描けないので素の表示に降格する。
        #expect(controller.store.displayMode == .rendered)

        controller.switchFile(to: swift1)
        #expect(controller.store.displayMode == .diff)

        // ⌘3 で差分を外すと、それも窓単位で引き継ぐ。
        controller.documentPresenter.toggleDiff()
        controller.switchFile(to: swift2)
        #expect(!controller.store.displayMode.showsDiff)
    }

    /// TASK-941: 窓の差分を外すのは ⌘3 だけ。側の選択(⌘1 / ⌘2 / ⌘U)で差分が外れるのは
    /// その側で差分を描けないからで、窓の差分オンまでは消さない
    /// (Mermaid はソース側でしか差分を描けない)。
    @Test("差分を描けない側を選んで差分が外れても、窓の差分オンは残る")
    func choosingSideWithoutDiffKeepsWindowDiff() {
        let swift1 = URL(fileURLWithPath: "/mock/first.swift")
        let mermaid = URL(fileURLWithPath: "/mock/chart.mmd")
        let controller = makeCodeController(file: swift1, extraFiles: [mermaid])
        defer { controller.close() }
        controller.documentPresenter.toggleDiff()
        controller.switchFile(to: mermaid)
        #expect(controller.store.displayMode == .diff)

        controller.selectSide(toSource: false)
        #expect(controller.store.displayMode == .rendered)

        controller.switchFile(to: swift1)
        #expect(controller.store.displayMode == .diff)
    }

    /// TASK-941: 窓が覚えるのは差分の有無だけで、側(レンダリング / ソース)はファイルごと。
    @Test("差分オンの窓でも、表示の側はファイルごとの記憶に従う")
    func sideIsStillRememberedPerFileUnderDiff() {
        let controller = makeController(file: file1, extraFiles: [file2])
        defer { controller.close() }
        controller.setDisplayMode(.source)
        controller.switchFile(to: file2)
        controller.documentPresenter.toggleDiff()
        #expect(controller.store.displayMode == .renderedDiff)

        controller.switchFile(to: file1)
        #expect(controller.store.displayMode == .diff)

        controller.switchFile(to: file2)
        #expect(controller.store.displayMode == .renderedDiff)
    }

    private func makeCodeController(file: URL, extraFiles: [URL]) -> ViewerWindowController {
        ViewerWindowControllerFixture(
            file: file, extraFiles: extraFiles, contents: "let a = 1",
            defaults: makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.diff")
        ).controller
    }

    /// TASK-368: プレビューを持たない種別(.code)は保存値が `.rendered` のままソースを出している。
    /// 遷移判定を保存値で行うと、選択済みの source セグメント・⌘2・パス無し `befold --source` が
    /// 遷移扱いになり、スクロール位置が rendered キーへ退避されたまま空の source キーから
    /// 復元されて先頭へ飛ぶ。判定を effectiveDisplayMode に寄せた結果がここで守られる。
    @Test("コード種別で選択済みの source を選び直しても遷移せず、記憶も書かれない")
    func selectingAlreadyShownSourceModeOnCodeFileIsNoOp() async {
        let code = URL(fileURLWithPath: "/mock/sample.swift")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.code")
        let controller = ViewerWindowControllerFixture(
            file: code, contents: "let a = 1", defaults: defaults
        ).controller
        defer { controller.close() }
        // fileType はロード完了時に確定する。確定前は showsCodeContent が false で
        // effectiveDisplayMode も .rendered のままなので、再現条件が整うまで待つ。
        await waitForDeliveryOnMainActor { controller.store.showsCodeContent }

        // 保存値は .rendered のまま、表示は既にソース。
        #expect(controller.displayMode == .rendered)
        #expect(controller.effectiveDisplayMode == .source)

        controller.setDisplayMode(.source)

        #expect(controller.displayMode == .rendered)
        #expect(controller.effectiveDisplayMode == .source)
        // 意味の無い .source が記憶されていないこと(記録自体が起きていない)。
        #expect(controller.documentPresenter.restoredDisplayMode(for: code) == .rendered)
    }

    /// 上の no-op 化が、コード種別からの正当な遷移まで塞いでいないことを押さえる。
    @Test("コード種別でも差分への遷移は従来どおり行われる")
    func selectingDiffModeOnCodeFileStillTransitions() {
        let code = URL(fileURLWithPath: "/mock/sample.swift")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.code")
        let controller = ViewerWindowControllerFixture(
            file: code, contents: "let a = 1", defaults: defaults
        ).controller
        defer { controller.close() }

        // 差分を出す入口は ⌘3(toggleDiff)。窓の差分の有無を書くのもここだけ(TASK-941)。
        controller.documentPresenter.toggleDiff()

        #expect(controller.displayMode == .diff)
        #expect(controller.documentPresenter.restoredDisplayMode(for: code) == .diff)
    }

    /// TASK-370: cmd+U は「往復」であって「.source の指定」ではない。離脱側の cmd+U が
    /// 記憶を .rendered で上書きするため、戻り先を記憶から読むと必ず .source に落ち、
    /// そのファイルの .diff が永久に失われる。戻り先の記憶が壊れたらここが落ちる。
    @Test("差分表示中の cmd+U 往復で差分表示に戻り、記憶の .diff も残る")
    func toggleSourceViewRoundTripPreservesDiffMode() {
        let code = URL(fileURLWithPath: "/mock/sample.swift")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.roundTrip")
        let controller = ViewerWindowControllerFixture(
            file: code, contents: "let a = 1", defaults: defaults
        ).controller
        defer { controller.close() }

        controller.documentPresenter.toggleDiff()
        #expect(controller.displayMode == .diff)

        controller.toggleSourceView(nil)
        #expect(controller.displayMode == .rendered)

        controller.toggleSourceView(nil)

        #expect(controller.displayMode == .diff)
        #expect(controller.documentPresenter.restoredDisplayMode(for: code) == .diff)
    }

    /// 戻り先の記憶はソース系モードへ入った時点で捨てる。捨てないと、往復の間に
    /// ⌘2 で source を選び直しても次の往復が差分へ戻ってしまう。
    @Test("往復の間に source を明示選択したら、その後の cmd+U は差分へ戻らない")
    func explicitSourceSelectionClearsRememberedDiffTarget() {
        let code = URL(fileURLWithPath: "/mock/sample.swift")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.clearTarget")
        let controller = ViewerWindowControllerFixture(
            file: code, contents: "let a = 1", defaults: defaults
        ).controller
        defer { controller.close() }

        controller.setDisplayMode(.diff)
        controller.toggleSourceView(nil)
        controller.setDisplayMode(.source)
        controller.toggleSourceView(nil)
        #expect(controller.displayMode == .rendered)

        controller.toggleSourceView(nil)

        #expect(controller.displayMode == .source)
    }

    /// cmd+U は差分の有無を保って側を替える(TASK-934)。レンダリング差分からはソース差分へ移り、
    /// 戻るとただのレンダリング表示ではなくレンダリング差分へ戻る(TASK-483)。
    @Test("レンダリング差分中の cmd+U 往復はソース差分を経てレンダリング差分に戻る")
    func toggleSourceViewRoundTripPreservesRenderedDiffMode() {
        let markdown = URL(fileURLWithPath: "/mock/note.md")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.renderedDiff")
        let controller = ViewerWindowControllerFixture(
            file: markdown, contents: "# a", defaults: defaults
        ).controller
        defer { controller.close() }

        controller.setDisplayMode(.renderedDiff)
        #expect(controller.displayMode == .renderedDiff)

        controller.toggleSourceView(nil)
        #expect(controller.displayMode == .diff)

        controller.toggleSourceView(nil)

        #expect(controller.displayMode == .renderedDiff)
    }

    /// ⌘1 / ⌘2 と ⌘3 が窓の表示モードへ届く配線(行き先の規則そのものは
    /// `ViewerDisplayModeTransitionTests` が測る / TASK-934)。
    @Test("⌘1 / ⌘2 は差分を保って側を替え、⌘3 はいまの側のまま差分を外す")
    func sideSelectionKeepsDiffAndDiffToggleDropsIt() {
        let markdown = URL(fileURLWithPath: "/mock/note.md")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.sideAndDiff")
        let controller = ViewerWindowControllerFixture(
            file: markdown, contents: "# a", defaults: defaults
        ).controller
        defer { controller.close() }

        controller.setDisplayMode(.diff)
        controller.selectSide(toSource: false)
        #expect(controller.displayMode == .renderedDiff)

        controller.toggleDiff(nil)
        #expect(controller.displayMode == .rendered)

        controller.toggleDiff(nil)
        #expect(controller.displayMode == .renderedDiff)
    }

    /// 記憶はファイル単位。別ファイルへ移った先で cmd+U が前のファイルの差分表示を
    /// 引き継がないこと(粒度が壊れたらここが落ちる)。
    @Test("cmd+U の戻り先は別ファイルへ引き継がれない")
    func rememberedToggleTargetDoesNotLeakAcrossFiles() {
        let swift1 = URL(fileURLWithPath: "/mock/first.swift")
        let swift2 = URL(fileURLWithPath: "/mock/second.swift")
        let defaults = makeIsolatedDefaults(prefix: "ViewerWindowControllerSourceModeTests.leak")
        let controller = ViewerWindowControllerFixture(
            file: swift1, extraFiles: [swift2], contents: "let a = 1", defaults: defaults
        ).controller
        defer { controller.close() }

        controller.setDisplayMode(.diff)
        controller.toggleSourceView(nil)
        controller.switchFile(to: swift2)
        #expect(controller.displayMode == .rendered)

        controller.toggleSourceView(nil)

        #expect(controller.displayMode == .source)
    }
}
