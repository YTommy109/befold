@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@MainActor
struct DiffDisplayPreferenceTests {
    private func makeDefaults(_ name: String) -> InMemoryKeyValueStorage {
        InMemoryKeyValueStorage()
    }

    @Test("既定はインライン")
    func defaultsToInline() {
        let preference = DiffDisplayPreference(storage: makeDefaults(#function))

        #expect(preference.layout == .inline)
    }

    @Test("レイアウトが永続化される")
    func persistsLayout() {
        let storage = makeDefaults(#function)
        let preference = DiffDisplayPreference(storage: storage)

        preference.layout = .sideBySide

        #expect(DiffDisplayPreference(storage: storage).layout == .sideBySide)
    }

    @Test("壊れたレイアウト保存値はインラインへ落ちる")
    func fallsBackToInlineForUnknownLayout() {
        let storage = makeDefaults(#function)
        storage.set("bogus", forKey: "SourceDiffLayout")

        #expect(DiffDisplayPreference(storage: storage).layout == .inline)
    }
}
