@testable import befold

/// テスト専用: 保存値を用意する。
///
/// 本番の記録は `SidebarListingCoordinator.applyDisplayChange(_:)` が変えたキーだけを
/// `SidebarDisplayRecorder` へ渡す形なので、4 値をまとめて書く口は本体に置かない。
extension SidebarDisplayDefaults {
    /// 4 値をまとめて記録する。
    func record(_ settings: SidebarDisplaySettings) {
        let recorder = binding().recorder
        let changes: [SidebarDisplayChange] = [
            .toggleHiddenFiles, .toggleChangedFilesOnly, .toggleLayoutMode, .setSortOrder(settings.sortOrder),
        ]
        for change in changes {
            recorder.record(change, in: settings)
        }
    }

    /// 1 値だけを変えて記録する。
    func record(_ mutate: (inout SidebarDisplaySettings) -> Void) {
        var next = settings
        mutate(&next)
        record(next)
    }
}
