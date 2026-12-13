import Foundation

/// 検索バーの3トグル(大文字小文字区別・単語マッチ・正規表現)を UserDefaults に永続化する。
/// ファイル単位ではなくアプリ全体で共有する単一の状態(ZoomStore の per-file 方式とは異なる)。
@MainActor
public final class FindOptionsPreference {
    private let storage: any KeyValueStorage

    public var caseSensitive: Bool {
        didSet { storage.set(caseSensitive, for: SettingKeys.findCaseSensitive) }
    }

    public var wholeWord: Bool {
        didSet { storage.set(wholeWord, for: SettingKeys.findWholeWord) }
    }

    public var useRegex: Bool {
        didSet { storage.set(useRegex, for: SettingKeys.findUseRegex) }
    }

    public init(storage: any KeyValueStorage) {
        self.storage = storage
        caseSensitive = storage.value(SettingKeys.findCaseSensitive)
        wholeWord = storage.value(SettingKeys.findWholeWord)
        useRegex = storage.value(SettingKeys.findUseRegex)
    }
}
