@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@MainActor
@Suite
struct CodeFontPreferenceTests {
    private func makeDefaults() -> InMemoryKeyValueStorage {
        InMemoryKeyValueStorage()
    }

    @Test("初期状態はファミリー・サイズともに nil(未カスタマイズ)")
    func defaultsWhenUnset() {
        let pref = CodeFontPreference(storage: makeDefaults())
        #expect(pref.fontFamily == nil)
        #expect(pref.fontSizePoints == nil)
    }

    @Test("設定値が UserDefaults に永続化され再読込で復元される")
    func persistsAndRestores() {
        let storage = makeDefaults()
        let pref = CodeFontPreference(storage: storage)
        pref.fontFamily = "SF Mono"
        pref.fontSizePoints = 13

        let reloaded = CodeFontPreference(storage: storage)
        #expect(reloaded.fontFamily == "SF Mono")
        #expect(reloaded.fontSizePoints == 13)
    }

    @Test("範囲外サイズは読み込み時に既定へ丸める")
    func clampsOutOfRangeSizeOnLoad() {
        let storage = makeDefaults()
        storage.set(999.0, forKey: "CodeFontSizePoints")
        let pref = CodeFontPreference(storage: storage)
        #expect(pref.fontSizePoints == CodeFontPreference.defaultPoints)
    }

    @Test("post-init の範囲外サイズも didSet で既定へ丸める")
    func clampsOutOfRangeSizeOnAssignment() {
        let pref = CodeFontPreference(storage: makeDefaults())
        pref.fontSizePoints = 999
        #expect(pref.fontSizePoints == CodeFontPreference.defaultPoints)
    }
}
