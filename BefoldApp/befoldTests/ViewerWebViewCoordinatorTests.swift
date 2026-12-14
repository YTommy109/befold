@testable import befold
import BefoldKit
@testable import BefoldRenderKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
struct ViewerWebViewCoordinatorTests {
    struct DirectHTMLCase: Sendable, CustomTestStringConvertible {
        let name: String
        let fileType: FileType
        let isSourceMode: Bool
        let hasFilePath: Bool
        let features: RendererFeatures
        let expected: Bool
        var testDescription: String {
            name
        }
    }

    private static let directHTMLURL = URL(fileURLWithPath: "/tmp/page.html")

    static let directHTMLCases: [DirectHTMLCase] = [
        DirectHTMLCase(
            name: "html・レンダリング表示・ファイル有り・allowDirectHTML有効 → 直接HTMLモードに入る",
            fileType: .html, isSourceMode: false, hasFilePath: true,
            features: .allEnabled, expected: true
        ),
        DirectHTMLCase(
            name: "allowDirectHTML無効 → 条件を満たしても直接HTMLモードに入らない",
            fileType: .html, isSourceMode: false, hasFilePath: true,
            features: RendererFeatures(allowDirectHTML: false, embedImages: true), expected: false
        ),
        DirectHTMLCase(
            name: "ソース表示中は直接HTMLモードに入らない",
            fileType: .html, isSourceMode: true, hasFilePath: true,
            features: .allEnabled, expected: false
        ),
        DirectHTMLCase(
            name: "html以外は直接HTMLモードに入らない",
            fileType: .markdown, isSourceMode: false, hasFilePath: true,
            features: .allEnabled, expected: false
        ),
        DirectHTMLCase(
            name: "filePathがnilなら直接HTMLモードに入らない",
            fileType: .html, isSourceMode: false, hasFilePath: false,
            features: .allEnabled, expected: false
        ),
    ]

    @Test("直接HTMLモードへの遷移可否はallowDirectHTMLフラグとファイル種別/表示モードで決まる", arguments: directHTMLCases)
    func shouldEnterDirectHTMLMode(_ testCase: DirectHTMLCase) {
        let result = DirectHTMLModeController.shouldEnter(
            fileType: testCase.fileType, isSourceMode: testCase.isSourceMode,
            filePath: testCase.hasFilePath ? Self.directHTMLURL : nil,
            features: testCase.features
        )

        #expect(result == testCase.expected)
    }

    private static let fileA = URL(fileURLWithPath: "/tmp/a.md")
    private static let fileB = URL(fileURLWithPath: "/tmp/b.md")

    struct SwitchCase: Sendable, CustomTestStringConvertible {
        let name: String
        let filePath: URL
        let isSourceMode: Bool
        let lastRenderedFilePath: URL?
        let lastIsSourceMode: Bool?
        let expected: Bool
        var testDescription: String {
            name
        }
    }

    static let switchCases: [SwitchCase] = [
        SwitchCase(
            name: "同一ファイル・同一モードのライブリロード/行番号トグル",
            filePath: fileA, isSourceMode: false,
            lastRenderedFilePath: fileA, lastIsSourceMode: false, expected: false
        ),
        SwitchCase(
            name: "ファイル切替",
            filePath: fileA, isSourceMode: false,
            lastRenderedFilePath: fileB, lastIsSourceMode: false, expected: true
        ),
        SwitchCase(
            name: "モード切替(レンダリング→ソース)",
            filePath: fileA, isSourceMode: true,
            lastRenderedFilePath: fileA, lastIsSourceMode: false, expected: true
        ),
        SwitchCase(
            name: "初回描画(lastRenderedFilePath 未設定)",
            filePath: fileA, isSourceMode: false,
            lastRenderedFilePath: nil, lastIsSourceMode: false, expected: true
        ),
        SwitchCase(
            name: "初回描画(lastIsSourceMode 未設定)",
            filePath: fileA, isSourceMode: false,
            lastRenderedFilePath: fileA, lastIsSourceMode: nil, expected: true
        ),
    ]

    @Test("ファイル/モードが変わらない再描画は切替として扱わない", arguments: switchCases)
    func isFileOrModeSwitch(_ testCase: SwitchCase) {
        // 文書 ID を持たない入力(パスで比べる側)の規則。ID で比べる側は ViewerRendererContentUpdateTests。
        let result = RenderedStateMirror.isFileOrModeSwitch(
            incoming: RenderedStateMirror(filePath: testCase.filePath, isSourceMode: testCase.isSourceMode),
            rendered: RenderedStateMirror(
                filePath: testCase.lastRenderedFilePath, isSourceMode: testCase.lastIsSourceMode
            )
        )

        #expect(result == testCase.expected)
    }

    // MARK: - messageHandlerNames

    @Test("allowsInteractiveBridging: true(既定)では referenceActivated/loadMoreLines を含む全ハンドラを登録する")
    func messageHandlerNamesIncludesAllWhenInteractiveBridgingEnabled() {
        let names = ViewerWebViewFactory.messageHandlerNames(for: .allEnabled)

        #expect(names.contains(ViewerBridgeMessage.referenceActivated.rawValue))
        #expect(names.contains(ViewerBridgeMessage.loadMoreLines.rawValue))
        #expect(names.contains(ViewerBridgeMessage.resolveReferences.rawValue))
        #expect(names.contains(ViewerBridgeMessage.referenceContextMenu.rawValue))
        #expect(names.contains(ViewerBridgeMessage.zoomChanged.rawValue))
        #expect(names.contains(ViewerBridgeMessage.findOptionsChanged.rawValue))
        #expect(names.contains(ViewerBridgeMessage.jumpLevelsChanged.rawValue))
        #expect(names.count == 7)
    }

    @Test("allowsInteractiveBridging: false では referenceActivated/loadMoreLines を登録しない(多層防御)")
    func messageHandlerNamesExcludesInteractiveHandlersWhenDisabled() {
        let features = RendererFeatures.quickLookRestricted
        let names = ViewerWebViewFactory.messageHandlerNames(for: features)

        #expect(!names.contains(ViewerBridgeMessage.referenceActivated.rawValue))
        #expect(!names.contains(ViewerBridgeMessage.loadMoreLines.rawValue))
        #expect(!names.contains(ViewerBridgeMessage.resolveReferences.rawValue))
        // ズーム・検索の通知は静的1回読込でも安全なため登録を維持する。
        #expect(names.contains(ViewerBridgeMessage.zoomChanged.rawValue))
        #expect(names.contains(ViewerBridgeMessage.findOptionsChanged.rawValue))
        // 見出しジャンプのレベル通知も静的 1 回読込で安全（受け手の記録口は nil で無害化される）。
        #expect(names.contains(ViewerBridgeMessage.jumpLevelsChanged.rawValue))
        #expect(names.count == 3)
    }

    // MARK: - userScriptSources

    /// 実 WebView は作らない。makeWebView がロード前に登録するのはこの一覧そのもの(TASK-662.2)。
    @Test("描画面の構成がコードフォント設定をロード前スクリプトへ注入する")
    @MainActor
    func userScriptSourcesInjectCodeFontScripts() {
        let sources = ViewerWebViewFactory.userScriptSources(
            options: ViewerRenderer().surfaceOptions(
                initialZoom: 1.0, findOptionsPreference: nil,
                codeFontFamily: "Menlo", codeFontSizePoints: 14
            )
        )

        #expect(sources.contains { $0.contains("_mmdMonoFontFamily") && $0.contains("Menlo") })
        #expect(sources.contains { $0.contains("_mmdCodeFontSize") && $0.contains("14") })
    }

    // MARK: - renderableContent(ローカル画像埋め込み)

    /// InMemoryFileReader を背にした MarkdownImageEmbedder を注入(TASK-116.12)して、
    /// 実 PNG ファイル無しに埋め込み/非埋め込み分岐を検証する。
    private static let embedImageURL = URL(fileURLWithPath: "/tmp/coordinator/image.png")
    private static let embedMarkdownURL = URL(fileURLWithPath: "/tmp/coordinator/doc.md")
    private static let embedMarkdown = "# Title\n\n![alt](image.png)\n"

    private func makeEmbedder() -> MarkdownImageEmbedder {
        let fileReader = InMemoryFileReader()
        fileReader.setDataFile(Data([0x89, 0x50, 0x4E, 0x47]), at: Self.embedImageURL)
        return MarkdownImageEmbedder(fileReader: fileReader)
    }

    @Test("レンダリング表示中はmarkdownのローカル画像参照をbase64に埋め込む")
    func renderedModeEmbedsLocalImages() {
        let result = RenderableContent.make(
            Self.embedMarkdown, fileType: .markdown, filePath: Self.embedMarkdownURL,
            isSourceMode: false, imageEmbedder: makeEmbedder()
        )

        #expect(result.content.contains("data:image/png;base64,"))
        #expect(!result.content.contains("(image.png)"))
    }

    @Test("ソース表示中はmarkdownのローカル画像参照をbase64に埋め込まない")
    func sourceModeDoesNotEmbedLocalImages() {
        let result = RenderableContent.make(
            Self.embedMarkdown, fileType: .markdown, filePath: Self.embedMarkdownURL,
            isSourceMode: true, imageEmbedder: makeEmbedder()
        )

        #expect(result.content == Self.embedMarkdown)
    }

    @Test("embedImages: false のときはレンダリング表示中でもmarkdownのローカル画像参照を埋め込まない")
    func embedImagesDisabledDoesNotEmbedLocalImages() {
        let result = RenderableContent.make(
            Self.embedMarkdown, fileType: .markdown, filePath: Self.embedMarkdownURL,
            isSourceMode: false, embedImages: false, imageEmbedder: makeEmbedder()
        )

        #expect(result.content == Self.embedMarkdown)
    }
}
