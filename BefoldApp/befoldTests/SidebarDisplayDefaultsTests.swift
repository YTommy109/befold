@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
@MainActor
struct SidebarDisplayDefaultsTests {
    private func makeDefaults() -> InMemoryKeyValueStorage {
        InMemoryKeyValueStorage()
    }

    @Test("デフォルトは非表示(false)")
    func defaultsToHiddenWhenUnsaved() {
        let preference = SidebarDisplayDefaults(storage: makeDefaults())

        #expect(preference.settings.showHiddenFiles == false)
    }

    @Test("トグルした値は UserDefaults に永続化され、次のインスタンスへ引き継がれる")
    func togglePersistsAcrossInstances() {
        let storage = makeDefaults()

        SidebarDisplayDefaults(storage: storage).record { $0.showHiddenFiles = true }

        #expect(SidebarDisplayDefaults(storage: storage).settings.showHiddenFiles == true)
    }

    private func makePreference(storage: any KeyValueStorage) -> SidebarDisplayDefaults {
        SidebarDisplayDefaults(storage: storage)
    }

    @Test("変更ファイル絞り込みのデフォルトは OFF")
    func changedFilesOnlyDefaultsToOff() {
        let preference = makePreference(storage: makeDefaults())

        #expect(preference.settings.showChangedFilesOnly == false)
    }

    @Test("変更ファイル絞り込みも永続化され、次のインスタンスへ引き継がれる")
    func changedFilesOnlyPersistsAcrossInstances() {
        let storage = makeDefaults()

        makePreference(storage: storage).record { $0.showChangedFilesOnly = true }

        #expect(makePreference(storage: storage).settings.showChangedFilesOnly == true)
    }

    /// 保存値の ON は、ビルド構成によらずそのまま ON として読む(TASK-187 で降格を撤去)。
    @Test("保存値が ON なら変更ファイル絞り込みはそのまま ON で読まれる")
    func changedFilesOnlyReadsStoredValueAsIs() {
        let storage = makeDefaults()
        SidebarDisplayDefaults(storage: storage).record { $0.showChangedFilesOnly = true }

        #expect(SidebarDisplayDefaults(storage: storage).settings.showChangedFilesOnly == true)
    }

    @Test("並び順のデフォルトはフォルダー優先")
    func sortOrderDefaultsToFoldersFirst() {
        #expect(SidebarDisplayDefaults(storage: makeDefaults()).settings.sortOrder == .foldersFirst)
    }

    @Test("並び順は永続化され、次のインスタンスへ引き継がれる")
    func sortOrderPersistsAcrossInstances() {
        let storage = makeDefaults()

        SidebarDisplayDefaults(storage: storage).record { $0.sortOrder = .alphabetical }

        #expect(SidebarDisplayDefaults(storage: storage).settings.sortOrder == .alphabetical)
    }

    /// 保存値が壊れていても既定へ倒す。ここが nil 落ちすると起動できなくなる。
    @Test("並び順の保存値が未知の文字列ならフォルダー優先へ倒す")
    func sortOrderFallsBackForUnknownRawValue() {
        let storage = makeDefaults()
        storage.set("bogus", forKey: "SidebarSortOrder")

        #expect(SidebarDisplayDefaults(storage: storage).settings.sortOrder == .foldersFirst)
    }

    @Test("2 つの設定は互いに独立して保存される")
    func settingsArePersistedIndependently() {
        let storage = makeDefaults()

        makePreference(storage: storage).record { $0.showChangedFilesOnly = true }

        let restored = makePreference(storage: storage)
        #expect(restored.settings.showHiddenFiles == false)
        #expect(restored.settings.showChangedFilesOnly == true)
    }
}
