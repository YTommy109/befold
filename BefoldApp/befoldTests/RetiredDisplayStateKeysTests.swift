@testable import befold
@testable import BefoldCore
@testable import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 読み手が無くなった旧キーが、既存ユーザーの storage から確実に消えることを検証する
/// （`.claude/rules/userdefaults.md`）。いずれも**移行しない**。`SettingsMigration` の版 1 の段を直に呼ぶ。
///
/// - スクロール位置・表示モード（TASK-565）: 永続化そのものをやめたので移行先が無い
/// - `WindowFrames`（TASK-583）: ファイル単位の寸法。実測 104 件あったが、そのどれを
///   「アプリ全体で 1 個」の値に選ぶかに根拠が無い
/// - `SidebarCollapsedStates`（TASK-909）: ファイル単位の開閉。全体の値は `SidebarLastToggledCollapsed`
@Suite
@MainActor
struct RetiredDisplayStateKeysTests {
    private let markdown = URL(fileURLWithPath: "/mock/note.md")

    /// 旧値があれば消える。1 つでも取りこぼすと、次に同名のキーを再利用したとき誤って読まれる。
    @Test("旧値のある 7 キーがすべて storage から消える")
    func removesAllRetiredKeys() {
        let storage = InMemoryKeyValueStorage()
        storage.set([markdown.normalizedPathKey: 120.0], forKey: "ViewerScrollPositions.rendered")
        storage.set([markdown.normalizedPathKey: 340.0], forKey: "ViewerScrollPositions.source")
        storage.set([markdown.normalizedPathKey: "source"], forKey: "ViewerDisplayModes")
        storage.set([markdown.normalizedPathKey: true], forKey: "ViewerSourceModes")
        storage.set(true, forKey: "SourceDiffEnabled")
        storage.set([markdown.normalizedPathKey: "0 0 900 700 0 0 1920 1080"], forKey: "WindowFrames")
        storage.set([markdown.normalizedPathKey: false], forKey: "SidebarCollapsedStates")

        SettingsMigration.removeRetiredDisplayStateKeys(from: storage)

        for key in SettingsMigration.retiredDisplayStateKeys {
            #expect(storage.object(forKey: key) == nil, "\(key) が残っている")
        }
    }

    /// 旧値が無ければ何も起きない（他のキーを巻き添えにしない）。
    @Test("旧値が無ければ他のキーに触らない")
    func leavesOtherKeysAlone() {
        let storage = InMemoryKeyValueStorage()
        storage.set([markdown.normalizedPathKey: 1.25], forKey: "ViewerZoomLevels")

        SettingsMigration.removeRetiredDisplayStateKeys(from: storage)

        #expect((storage.object(forKey: "ViewerZoomLevels") as? [String: Any]) != nil)
        for key in SettingsMigration.retiredDisplayStateKeys {
            #expect(storage.object(forKey: key) == nil)
        }
    }

    /// 移行済みの状態（新キーだけがある）で、掃除が新キーを巻き添えにしないこと。
    /// `WindowFrameLastUserAdjusted` は現役なので、旧キーの掃除で消えてはいけない。
    @Test("移行済みでも現役のキーは消えない")
    func keepsTheLiveKeyWhenAlreadyMigrated() {
        let storage = InMemoryKeyValueStorage()
        storage.set("0 0 1400 1000 0 0 1920 1080", forKey: "WindowFrameLastUserAdjusted")
        storage.set(false, forKey: "SidebarLastToggledCollapsed")
        storage.set([markdown.normalizedPathKey: "0 0 900 700 0 0 1920 1080"], forKey: "WindowFrames")

        SettingsMigration.removeRetiredDisplayStateKeys(from: storage)

        #expect((storage.object(forKey: "WindowFrameLastUserAdjusted") as? String) == "0 0 1400 1000 0 0 1920 1080")
        #expect(storage.object(forKey: "SidebarLastToggledCollapsed") as? Bool == false)
        #expect(storage.object(forKey: "WindowFrames") == nil)
    }

    /// 掃除の一覧は凍結している。縮めると上のテストは通ってしまい、足しても版 1 を済ませた利用者には
    /// 届かない(段は版数で 1 度だけ走る)。次に廃止するキーは `SettingsMigration.steps` の末尾に新しい段を足して消す。
    @Test("掃除する旧キーの一覧が変わっていない(凍結。足すなら新しい段へ)")
    func listsExactlyTheRetiredKeys() {
        #expect(SettingsMigration.retiredDisplayStateKeys == [
            "ViewerScrollPositions.rendered",
            "ViewerScrollPositions.source",
            "ViewerDisplayModes",
            "ViewerSourceModes",
            "SourceDiffEnabled",
            "WindowFrames",
            "SidebarCollapsedStates",
        ])
    }
}

/// スクロール位置と表示モードが **UserDefaults へ書かれない** ことを、窓を通した
/// 実操作で押さえる（TASK-565）。永続化が復活したらここが落ちる。
///
/// `InMemoryKeyValueStorage` はメモリ上の実装で、`dictionaryRepresentation()` は
/// 「このテストが書いたもの」だけを返す。したがってキー集合の増分をそのまま比較できる。
@Suite
@MainActor
struct VolatileDisplayStateTests {
    private let file = URL(fileURLWithPath: "/mock/note.md")
    private let other = URL(fileURLWithPath: "/mock/other.md")

    @Test("スクロール位置と表示モードの操作は UserDefaults のキーを増やさない")
    func doesNotWriteVolatileStateToDefaults() {
        let storage = InMemoryKeyValueStorage()
        let controller = ViewerWindowControllerFixture(
            file: file, extraFiles: [other], contents: "# hi", storage: storage
        ).controller
        defer { controller.close() }
        let before = Set(storage.dictionaryRepresentation().keys)

        controller.documentPresenter.recordScrollPosition(120, for: file, mode: .rendered)
        controller.setDisplayMode(.source)
        controller.switchFile(to: other)
        controller.switchFile(to: file)

        #expect(Set(storage.dictionaryRepresentation().keys) == before)
        // 記憶そのものは効いている（何も起きていないから増えなかった、ではない）。
        #expect(controller.isSourceMode)
    }
}
