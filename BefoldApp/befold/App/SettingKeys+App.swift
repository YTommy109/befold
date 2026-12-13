import BefoldKit
import Foundation

/// アプリ側の型が値になる設定と、アプリ側のストアが使う設定の宣言(TASK-945.1)。
/// 宣言の置き場の決まりは `SettingKeys`(BefoldKit)の doc を参照。
extension SettingKeys {
    // MARK: - セッション

    static let sessionOpenFilePaths = SessionSetting<[String]>.stringArray("SessionOpenFilePaths")
    static let sessionLayout = SessionSetting<SessionLayout>.json("SessionLayout", default: SessionLayout(groups: []))
    static let sessionActiveFilePath = SessionSetting<String?>.optionalString("SessionActiveFilePath")

    // MARK: - 最近使ったもの

    static let recentDocumentPaths = AppSetting<[String]>.stringArray("RecentDocumentPaths")
    static let recentRepositories = AppSetting<[RecentRepositoryEntry]>.json("RecentRepositories", default: [])

    // MARK: - 窓の出発点(窓ごとのライブ値に対する保存値。ADR 0002)

    static let showHiddenFiles = WindowDefaultSetting<Bool>.bool("ShowHiddenFiles", default: false)
    static let showChangedFilesOnly = WindowDefaultSetting<Bool>.bool("ShowChangedFilesOnly", default: false)
    /// キーが無い・知らない値は従来表示へ倒す。新しい表示を既定にすると、保存値を読めなかった
    /// だけで見た目が変わる。
    static let sidebarLayoutMode = WindowDefaultSetting<SidebarLayoutMode>.rawRepresentable(
        "SidebarLayoutMode", default: .drillDown
    )
    static let sidebarSortOrder = WindowDefaultSetting<SortOrder>.rawRepresentable(
        "SidebarSortOrder", default: .foldersFirst
    )
    /// `h1` 形式の配列で保存する。未設定は既定の見出しレベル、空配列は「すべてオフ」(TASK-485.2)。
    static let headingJumpLevels = WindowDefaultSetting<HeadingJumpLevels>(
        "HeadingJumpLevels",
        default: .default,
        decode: { ($0 as? [String]).map { HeadingJumpLevels.stored($0) } },
        encode: { $0.storedValue }
    )
    static let showLineNumbers = WindowDefaultSetting<Bool>.bool("ShowLineNumbers", default: false)
    /// 未操作なら閉じた状態(true)。
    static let sidebarLastToggledCollapsed = WindowDefaultSetting<Bool>.bool(
        "SidebarLastToggledCollapsed", default: true
    )
    /// 窓の種類ごとに 1 つ(TASK-593.5)。値は `NSWindow.frameDescriptor`。
    static let windowFrameLastUserAdjusted = WindowDefaultSetting<String?>.optionalString(
        "WindowFrameLastUserAdjusted"
    )
    static let windowFrameLastUserAdjustedSlide = WindowDefaultSetting<String?>.optionalString(
        "WindowFrameLastUserAdjustedSlide"
    )

    // MARK: - アプリ全体の表示設定

    static let sourceDiffLayout = AppSetting<ViewerDiffLayout>.rawRepresentable("SourceDiffLayout", default: .inline)
    static let codeFontFamily = AppSetting<String?>.optionalString("CodeFontFamily")
    static let codeFontSizePoints = AppSetting<Double?>.optionalDouble("CodeFontSizePoints")
    static let csvNumberGrouping = AppSetting<Bool>.bool("CsvNumberGrouping", default: true)
    static let csvNegativeStyle = AppSetting<CsvNegativeStyle>.rawRepresentable("CsvNegativeStyle", default: .plain)
    /// 書き手はアプリに無い(`defaults write` で切り替える)。
    static let updateChannel = AppSetting<UpdateChannel>.rawRepresentable("UpdateChannel", default: .stable)

    // MARK: - ファイルごと

    static let viewerZoomLevels = PerPathSetting<[String: Double]>.pathDictionary("ViewerZoomLevels")
}
