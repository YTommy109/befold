import BefoldKit
import Foundation
import Testing

/// `SettingKey` と `KeyValueStorage` の拡張が、未設定・型違い・読めない値を宣言どおりに扱うこと
/// (TASK-945.1)。ストアごとのテストはこの規則を前提にする。
@Suite
struct SettingKeyTests {
    private enum Mode: String, Sendable { case first, second }

    private struct Payload: Codable, Equatable, Sendable { var count: Int }

    @Test("未設定のキーは宣言した既定値を読む")
    func absentKeyReadsDefault() {
        let storage = InMemoryKeyValueStorage()
        #expect(storage.value(AppSetting<Bool>.bool("Flag", default: true)) == true)
        #expect(storage.value(AppSetting<[String]>.stringArray("List", default: ["a"])) == ["a"])
        #expect(storage.hasValue(AppSetting<Bool>.bool("Flag", default: true)) == false)
    }

    @Test("書いた値は false や空配列でも既定値に戻らない")
    func writtenFalsyValuesSurvive() {
        let storage = InMemoryKeyValueStorage()
        let flag = AppSetting<Bool>.bool("Flag", default: true)
        let list = AppSetting<[String]>.stringArray("List", default: ["a"])
        storage.set(false, for: flag)
        storage.set([], for: list)
        #expect(storage.value(flag) == false)
        #expect(storage.value(list) == [])
    }

    @Test("型の違う値は既定値として読み、読めない値として区別できる")
    func wrongTypeReadsDefault() {
        let storage = InMemoryKeyValueStorage()
        let flag = AppSetting<Bool>.bool("Flag", default: true)
        storage.set("YES", forKey: flag.name)
        #expect(storage.value(flag) == true)
        guard case .undecodable = storage.load(flag) else {
            Issue.record("型違いは .undecodable のはず")
            return
        }
    }

    @Test("知らない列挙値は既定値になる")
    func unknownRawValueReadsDefault() {
        let storage = InMemoryKeyValueStorage()
        let mode = AppSetting<Mode>.rawRepresentable("Mode", default: .first)
        storage.set("removed-in-a-later-version", forKey: mode.name)
        #expect(storage.value(mode) == .first)
        storage.set(.second, for: mode)
        #expect(storage.object(forKey: mode.name) as? String == "second")
        #expect(storage.value(mode) == .second)
    }

    @Test("JSON は往復し、壊れた Data は読めない値になる")
    func jsonRoundTripsAndDetectsCorruption() {
        let storage = InMemoryKeyValueStorage()
        let key = AppSetting<Payload>.json("Payload", default: Payload(count: 0))
        storage.set(Payload(count: 3), for: key)
        #expect(storage.value(key) == Payload(count: 3))
        storage.set(Data("not json".utf8), forKey: key.name)
        guard case .undecodable = storage.load(key) else {
            Issue.record("壊れた JSON は .undecodable のはず")
            return
        }
        #expect(storage.value(key) == Payload(count: 0))
    }

    @Test("省略可能な設定に nil を書くとキーごと消える")
    func writingNilToOptionalRemovesKey() {
        let storage = InMemoryKeyValueStorage()
        let key = AppSetting<String?>.optionalString("Name")
        storage.set("x", for: key)
        #expect(storage.hasValue(key))
        storage.set(nil, for: key)
        #expect(storage.hasValue(key) == false)
        #expect(storage.value(key) == nil)
    }

    @Test("インスタンスごとに独立している")
    func instancesAreIndependent() {
        let first = InMemoryKeyValueStorage()
        let second = InMemoryKeyValueStorage()
        first.set(1, forKey: "k")
        #expect(second.object(forKey: "k") == nil)
    }
}
