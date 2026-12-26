@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// CLI の上書き(`--sort` / `--hidden-files` / `--changed-only`)は窓のライブ値だけを変え、保存値へ漏れないこと(TASK-945.3)。
///
/// 以前は利用者が別の値を変えたとき、記録口へライブ値 4 つをまとめて渡していたため、
/// 上書きした値まで「次に開く窓の出発点」として保存されていた。
@Suite
@MainActor
struct SidebarCLIOverrideRecordingTests {
    private func makeNavigator(
        _ defaults: SidebarDisplayDefaults, overrides: SidebarDisplayOverrides = .none
    ) -> SidebarNavigator {
        SidebarNavigator(
            currentDirectory: FileManager.default.temporaryDirectory, entries: [], selection: nil,
            home: FileManager.default.temporaryDirectory, displayDefaults: defaults.binding(),
            overrides: overrides,
            directoryLister: { _, _, _ in DirectoryListing(rootChildren: []) },
            git: SidebarGitReadingStub(repositoryRoot: { _ in nil }),
            gitIndexHub: GitIndexWatchHub()
        )
    }

    @Test("--sort で開いた窓で別の値を変えても、並び順の保存値は変わらない")
    func creationOverrideIsNotRecorded() {
        let defaults = SidebarDisplayDefaults(storage: InMemoryKeyValueStorage())
        let navigator = makeNavigator(defaults, overrides: SidebarDisplayOverrides(sortOrder: .alphabetical))

        navigator.applyDisplayChange(.toggleHiddenFiles)

        #expect(defaults.settings.sortOrder == .foldersFirst)
        #expect(defaults.settings.showHiddenFiles)
    }

    @Test("既存の窓へ --sort を当てた後に別の値を変えても、並び順の保存値は変わらない")
    func laterOverrideIsNotRecorded() {
        let defaults = SidebarDisplayDefaults(storage: InMemoryKeyValueStorage())
        let navigator = makeNavigator(defaults)
        navigator.fileListModel.display.applyCLIOverride(SidebarDisplayOverrides(sortOrder: .alphabetical))

        navigator.applyDisplayChange(.toggleHiddenFiles)

        #expect(defaults.settings.sortOrder == .foldersFirst)
        #expect(defaults.settings.showHiddenFiles)
    }

    @Test("--changed-only で絞り込んだ後に別の値を変えても、絞り込みの保存値は変わらない", arguments: [true, false])
    func changedOnlyIsNotRecorded(appliesAtCreation: Bool) {
        let defaults = SidebarDisplayDefaults(storage: InMemoryKeyValueStorage())
        let overrides = CLIDisplayOverrides(CLIOpenOptions(showChangedFilesOnly: true)).sidebar
        let navigator = makeNavigator(defaults, overrides: appliesAtCreation ? overrides : .none)
        if !appliesAtCreation { navigator.fileListModel.display.applyCLIOverride(overrides) }
        #expect(navigator.fileListModel.display.showChangedFilesOnly)

        navigator.applyDisplayChange(.toggleHiddenFiles)

        #expect(!defaults.settings.showChangedFilesOnly)
        #expect(defaults.settings.showHiddenFiles)
    }
}
