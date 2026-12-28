@testable import befold
import BefoldKit
import Foundation
import Testing

/// サイドバーヘッダーの表示切り替え 4 種が、注入クロージャではなく
/// `FileListViewDelegate` を通って上位へ届くことの担保(TASK-586 / TASK-590)。
///
/// GUI 層は自動テスト対象外なので、ボタンそのものは押せない。ボタンが発行する記述を
/// 受ける `SidebarHeaderView.selectControl(_:)` を直接呼び、**Kind →
/// `SidebarDisplayChange` の対応表ごと** delegate に届く値で固定する。対応を入れ替えると
/// 落ちる。テストが通らないのは SwiftUI `Button` の中の `onSelectControl(control)`
/// 1 行だけで、そこに判断は無い。
///
/// ⋯ メニューの項目はここでは測らない(TASK-592)。項目が持つ `change` は
/// `SidebarHeaderControlsModelTests` が固定し、その値を delegate へ渡すのは
/// ここで測っている `perform` と同じ 1 本なので、対応表を再掲する余地が無い。
@MainActor
struct SidebarDisplayChangeRoutingTests {
    private func makeModel() -> FileListModel {
        FileListModel(
            currentDirectory: URL(fileURLWithPath: "/tmp/SidebarDisplayChangeRoutingTests"),
            entries: [],
            selection: nil
        )
    }

    private func makeHeader(
        model: FileListModel? = nil, delegate: FileListViewDelegateSpy
    ) -> SidebarHeaderView {
        SidebarHeaderView(model: model ?? makeModel(), delegate: delegate)
    }

    private func makeControl(_ kind: SidebarHeaderControl.Kind) -> SidebarHeaderControl {
        SidebarHeaderControl(kind: kind, systemImage: "circle", helpKey: "sidebar.more", isAccented: false)
    }

    @Test("ヘッダーのボタン Kind は対応する表示切り替えとして delegate へ届く", arguments: [
        (SidebarHeaderControl.Kind.layoutMode, SidebarDisplayChange.toggleLayoutMode),
        (SidebarHeaderControl.Kind.changedFilesOnly, SidebarDisplayChange.toggleChangedFilesOnly),
    ])
    func headerControlsReachDelegate(kind: SidebarHeaderControl.Kind, expected: SidebarDisplayChange) {
        let store = FileListViewDelegateStore()
        let spy = store.makeSpy()
        let header = makeHeader(delegate: spy)

        header.selectControl(makeControl(kind))

        #expect(spy.displayChanges == [expected])
    }

    /// 比較基準は表示 4 値ではないので、専用の口で届き、表示切り替えには混ざらない。
    @Test("比較基準の選択は delegate の専用の口へ届き、表示切り替えには混ざらない")
    func comparisonTargetReachesDelegate() {
        let store = FileListViewDelegateStore()
        let spy = store.makeSpy()
        let header = makeHeader(delegate: spy)

        header.selectComparisonTarget(.head)

        #expect(spy.comparisonTargets == [.head])
        #expect(spy.displayChanges.isEmpty)
    }

    /// 名前フィルターは窓の一時状態で、表示 4 値ではない。delegate へ上げず、
    /// ヘッダー内で開閉だけが動く。
    @Test("フィルターのボタンは delegate へ届かず、フィルター欄の開閉だけを動かす")
    func filterControlTogglesLocallyWithoutDelegate() {
        let store = FileListViewDelegateStore()
        let spy = store.makeSpy()
        let model = makeModel()
        let header = makeHeader(model: model, delegate: spy)

        header.selectControl(makeControl(.filter))
        #expect(model.transient.isFilterActive)
        header.selectControl(makeControl(.filter))
        #expect(!model.transient.isFilterActive)

        #expect(spy.displayChanges.isEmpty)
    }

    /// ⋯ は Menu が自前で開く。Kind が発行されても delegate へは何も届かない。
    @Test("⋯ のボタン Kind は何も起こさない")
    func overflowControlIsInert() {
        let store = FileListViewDelegateStore()
        let spy = store.makeSpy()
        let header = makeHeader(delegate: spy)

        header.selectControl(makeControl(.overflow))

        #expect(spy.displayChanges.isEmpty)
    }
}
