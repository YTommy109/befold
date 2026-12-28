import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// 既定（実コンテンツ）の構成でも窓を組み立てて閉じられることを固定する実経路のカナリア。
///
/// 他の窓のテストは `ViewerWindowControllerFixture`（プレースホルダの content）を使うので、
/// 既定の経路はここでしか通らない。既定の content は `DocumentSurfaceStack` で、PDF の面を常に持ち、
/// 文書が PDF でなければ WebView の面も作る。実 PDFView を作るので befoldPDFTests に置く
/// （TASK-948.3）。WebView のロードは待たないので、PDFView の解析がロードを止める
/// TASK-907 の形でこのテストが止まることはない。
@MainActor
@Suite
struct ViewerWindowDefaultContentTests {
    @Test("既定(実コンテンツ)構成でもウィンドウが構築・クローズできる")
    func defaultContentPathBuildsWindow() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "smoke.mmd", contents: "graph TD;")
        let storage = InMemoryKeyValueStorage()
        let controller = ViewerWindowController(
            opening: .document(file),
            shared: ViewerWindowDependencies(
                displayDefaults: SidebarDisplayDefaults(storage: storage),
                diffDisplayPreference: DiffDisplayPreference(storage: storage),
                findOptionsPreference: FindOptionsPreference(storage: storage),
                headingJumpLevelDefaults: WindowDefault(storage: storage, key: SettingKeys.headingJumpLevels),
                codeFontPreference: CodeFontPreference(storage: storage),
                csvNumberFormatPreference: CsvNumberFormatPreference(storage: storage),
                shortcutHintPreference: ShortcutHintPreference(storage: storage),
                mainMenu: { nil },
                zoomStore: ZoomStore(storage: storage),
                sidebarCollapseDefaults: WindowDefault(storage: storage, key: SettingKeys.sidebarLastToggledCollapsed),
                bookmarkStore: BookmarkStore(storage: storage),
                lineNumberDefaults: WindowDefault(storage: storage, key: SettingKeys.showLineNumbers),
                gitIndexWatchHub: GitIndexWatchHub(),
                home: FileManager.default.temporaryDirectory
            )
        )
        defer { controller.close() }
        #expect(controller.window != nil)
    }
}
