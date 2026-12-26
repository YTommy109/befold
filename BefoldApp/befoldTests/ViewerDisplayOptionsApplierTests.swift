import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 既存ウィンドウへの表示オプション適用規則そのものの検証。
///
/// openViewer 経由の経路疎通は ViewerWindowManagerDisplayOverridesTests が見ている。
/// こちらは「指定が無いフィールドに触らない」「開閉の優先順位」という規則を、
/// 開く経路を通さずに直接固定する(規則を壊しても経路テストは既定値どうしの一致で
/// 通ってしまう組み合わせがあるため)。
@Suite
@MainActor
struct ViewerDisplayOptionsApplierTests {
    private let file = URL(fileURLWithPath: "/mock/first.mmd")

    /// viewerSortOrder は未指定でも既定値(.foldersFirst)を返すため、指定の有無を
    /// sortOrder の nil で見ないと、無関係なオプション指定のたびに並び順が既定へ戻る。
    @Test("並び順の指定が無ければ、現在の並び順を書き換えない")
    func applyKeepsSortOrderWhenUnspecified() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ApplierSortOrder")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers(showing: file).first)
        controller.fileListModel.display.apply(.setSortOrder(.alphabetical))

        ViewerDisplayOptionsApplier.apply(
            CLIOpenOptions(showLineNumbers: true), to: controller, forceSidebarVisible: false
        )

        #expect(controller.fileListModel.display.sortOrder == .alphabetical)
        #expect(controller.store.showLineNumbers)
    }

    @Test("絞り込みの指定が無ければ現在の値を保ち、一覧も取り直さない")
    func applyKeepsChangedOnlyWhenUnspecified() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ApplierChangedOnlyUnspecified")
        defer { fixture.closeAll() }
        let controller = try #require(fixture.manager.openViewer(for: file))
        controller.fileListModel.display.apply(.toggleChangedFilesOnly)
        let listings = controller.sidebar.listingRequestCount

        ViewerDisplayOptionsApplier.apply(
            CLIOpenOptions(showLineNumbers: true), to: controller, forceSidebarVisible: false
        )

        #expect(controller.fileListModel.display.showChangedFilesOnly)
        #expect(controller.sidebar.listingRequestCount == listings)
    }

    @Test("サイドバーの値を複数指定しても、一覧の取り直しは 1 回")
    func applyRefreshesListingOnce() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ApplierListsOnce")
        defer { fixture.closeAll() }
        let controller = try #require(fixture.manager.openViewer(for: file))
        let listings = controller.sidebar.listingRequestCount

        ViewerDisplayOptionsApplier.apply(
            CLIOpenOptions(showHiddenFiles: true, showChangedFilesOnly: true, sortOrder: .alphabetical),
            to: controller, forceSidebarVisible: false
        )

        #expect(controller.sidebar.listingRequestCount == listings + 1)
    }

    @Test("サイドバーは CLI の明示指定がフォルダーオープンの強制表示より優先される")
    func applyPrefersExplicitSidebarOptionOverForcedVisibility() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ApplierSidebar")
        defer { fixture.closeAll() }
        fixture.manager.openViewer(for: file)
        let controller = try #require(fixture.manager.controllers(showing: file).first)

        let sidebar = RecordingSidebarCollapsible()
        controller.sidebarCollapsible = sidebar

        ViewerDisplayOptionsApplier.apply(
            CLIOpenOptions(showSidebar: false), to: controller, forceSidebarVisible: true
        )

        #expect(sidebar.requests == [true])
    }
}
