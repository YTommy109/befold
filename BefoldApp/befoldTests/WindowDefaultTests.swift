@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 窓の設定の保存値(`WindowDefault`)の規則。サイドバー開閉のキーで測る。
@Suite
@MainActor
struct WindowDefaultTests {
    private static let key = SettingKeys.sidebarLastToggledCollapsed

    @Test("未設定ならキーの既定値(開閉は閉じた状態)を返す")
    func savedValueDefaultsWhenUnset() {
        let saved = WindowDefault(storage: InMemoryKeyValueStorage(), key: Self.key)

        #expect(saved.savedValue)
    }

    @Test("記録した値は再起動をまたいで残り、後の記録で上書きされる")
    func recordSurvivesReloadAndLastWriteWins() {
        let storage = InMemoryKeyValueStorage()

        WindowDefault(storage: storage, key: Self.key).record(false)
        #expect(!WindowDefault(storage: storage, key: Self.key).savedValue)

        WindowDefault(storage: storage, key: Self.key).record(true)
        #expect(WindowDefault(storage: storage, key: Self.key).savedValue)
    }

    /// サイドバーの一覧は読み込むたびに記録口を呼ぶので、同値で書くと毎回の書き込みになる。
    @Test("保存値と同じ値の記録は書き込まない")
    func recordingTheSavedValueDoesNotWrite() {
        let storage = InMemoryKeyValueStorage()
        let saved = WindowDefault(storage: storage, key: Self.key)

        saved.record(true)

        #expect(storage.object(forKey: Self.key.name) == nil)
    }

    /// 窓の出発点は生成時の値で固定され、ほかの窓の記録は後から届かない(ADR 0002「窓の状態」)。
    @Test("binding の出発点は後の記録で変わらず、後に作った binding は記録後の値から始まる")
    func bindingIsMintedPerWindow() {
        let saved = WindowDefault(storage: InMemoryKeyValueStorage(), key: Self.key)
        let first = saved.binding()

        first.recording.record(false)
        let second = saved.binding()

        #expect(first.initialValue)
        #expect(!second.initialValue)
    }
}
