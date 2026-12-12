@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@MainActor
struct DiffDisplayPreferenceTests {
    private func makeDefaults(_ name: String) -> UserDefaults {
        makeIsolatedDefaults(prefix: "DiffDisplayPreferenceTests.\(name)")
    }

    @Test("既定はインライン")
    func defaultsToInline() {
        let preference = DiffDisplayPreference(defaults: makeDefaults(#function))

        #expect(preference.layout == .inline)
    }

    @Test("レイアウトが永続化される")
    func persistsLayout() {
        let defaults = makeDefaults(#function)
        let preference = DiffDisplayPreference(defaults: defaults)

        preference.layout = .sideBySide

        #expect(DiffDisplayPreference(defaults: defaults).layout == .sideBySide)
    }

    @Test("壊れたレイアウト保存値はインラインへ落ちる")
    func fallsBackToInlineForUnknownLayout() {
        let defaults = makeDefaults(#function)
        defaults.set("bogus", forKey: "SourceDiffLayout")

        #expect(DiffDisplayPreference(defaults: defaults).layout == .inline)
    }
}
