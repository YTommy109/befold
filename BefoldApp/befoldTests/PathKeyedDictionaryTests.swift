@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
struct PathKeyedDictionaryTests {
    private func makeDictionary(limit: Int = 10) -> PathKeyedDictionary<Double> {
        PathKeyedDictionary(storage: InMemoryKeyValueStorage(), key: .json("Test", default: []), limit: limit)
    }

    private func url(_ name: String) -> URL {
        URL(fileURLWithPath: "/files/\(name).mmd")
    }

    @Test("上限を超えたら、最後に書いたのが最も古い値から消える")
    func setValueEvictsTheOldestBeyondLimit() {
        let dict = makeDictionary(limit: 2)
        dict.setValue(1.1, for: url("a"))
        dict.setValue(1.2, for: url("b"))

        dict.setValue(1.3, for: url("c"))

        #expect(dict.value(for: url("a")) == nil)
        #expect(dict.value(for: url("b")) == 1.2)
        #expect(dict.value(for: url("c")) == 1.3)
    }

    @Test("書き直した値は最も新しくなり、追い出されない")
    func rewritingMakesTheValueNewest() {
        let dict = makeDictionary(limit: 2)
        dict.setValue(1.1, for: url("a"))
        dict.setValue(1.2, for: url("b"))
        dict.setValue(1.5, for: url("a"))

        dict.setValue(1.3, for: url("c"))

        #expect(dict.value(for: url("a")) == 1.5)
        #expect(dict.value(for: url("b")) == nil)
    }

    @Test("rename した値は新パスの既存値を置き換え、最も新しくなる")
    func migratedValueReplacesAndBecomesNewest() {
        let dict = makeDictionary(limit: 3)
        dict.setValue(1.1, for: url("old"))
        dict.setValue(1.2, for: url("new"))
        dict.setValue(1.3, for: url("b"))

        dict.migrateValue(from: url("old"), to: url("new"))
        dict.setValue(1.4, for: url("c"))
        dict.setValue(1.5, for: url("d"))

        #expect(dict.value(for: url("new")) == 1.1)
        #expect(dict.value(for: url("b")) == nil)
    }

    @Test
    func valueIsNilWhenUnsaved() {
        let dict = makeDictionary()

        #expect(dict.value(for: URL(fileURLWithPath: "/files/a.mmd")) == nil)
    }

    @Test
    func setValueRoundTrips() {
        let dict = makeDictionary()
        let url = URL(fileURLWithPath: "/files/a.mmd")

        dict.setValue(1.5, for: url)

        #expect(dict.value(for: url) == 1.5)
    }

    @Test("rename で旧キーの値が新キーへ移り旧キーは消える")
    func migrateValueMovesValueToNewKey() {
        let dict = makeDictionary()
        let old = URL(fileURLWithPath: "/files/old.mmd")
        let new = URL(fileURLWithPath: "/files/new.mmd")
        dict.setValue(1.75, for: old)

        dict.migrateValue(from: old, to: new)

        #expect(dict.value(for: new) == 1.75)
        #expect(dict.value(for: old) == nil)
    }

    @Test("旧キーに保存値がない migrate は新キーの既存値を上書きしない")
    func migrateValueWithoutSavedValueIsNoop() {
        let dict = makeDictionary()
        let old = URL(fileURLWithPath: "/files/old.mmd")
        let new = URL(fileURLWithPath: "/files/new.mmd")
        dict.setValue(1.5, for: new)

        dict.migrateValue(from: old, to: new)

        #expect(dict.value(for: new) == 1.5)
    }
}
