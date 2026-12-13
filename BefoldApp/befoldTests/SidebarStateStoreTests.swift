@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
@MainActor
struct SidebarStateStoreTests {
    @Test("未操作なら閉じた状態を返す")
    func lastToggledCollapsedDefaultsToTrueWhenUnsaved() {
        let store = SidebarStateStore(storage: InMemoryKeyValueStorage())

        #expect(store.lastToggledCollapsed)
    }

    @Test("最後の操作は再起動をまたいで残り、後の操作で上書きされる")
    func recordToggleSurvivesReloadAndLastWriteWins() {
        let storage = InMemoryKeyValueStorage()

        SidebarStateStore(storage: storage).recordToggle(false)
        #expect(!SidebarStateStore(storage: storage).lastToggledCollapsed)

        SidebarStateStore(storage: storage).recordToggle(true)
        #expect(SidebarStateStore(storage: storage).lastToggledCollapsed)
    }
}
