import BefoldKit
import Foundation
import Testing

/// ViewerBridge が組み立てるスクリプト文字列そのものの検証。
/// 同梱 JS/HTML との突合(契約のドリフト検知)は ViewerBridgeContractTests が担う。
@Suite
struct ViewerBridgeTests {
    static let options = ViewerRenderOptions(
        isSourceMode: false, showLineNumbers: false, diff: nil, diffLayout: .inline,
        truncation: .init(isTruncated: false, lineCount: 0, failed: false), docURL: nil, restoreScroll: nil
    )

    static func renderScript(
        _ content: String,
        _ fileType: FileType,
        options: ViewerRenderOptions = options
    ) -> String? {
        ViewerBridge.renderScript(
            content: content, type: fileType.jsValue, lang: fileType.renderLangArgument, options: options
        )
    }

    @Test("render 呼び出しの content が JSON エスケープされる")
    func renderScriptEscapesContentAsJSON() throws {
        let content = "graph TD; A[\"x\"]\n'; alert(1); '"

        let script = try #require(Self.renderScript(content, .mmd))

        #expect(script.hasPrefix("render(\""))
        #expect(script.contains("\", 'mmd', null, {"))
        // 改行・引用符は JSON エスケープされ、生の改行は script に現れない
        #expect(!script.contains("\n"))
    }

    /// FileType ごとに render の type と lang が正しく生成されること。lang が無い種別は null。
    @Test(arguments: [
        (content: "# Hi", fileType: FileType.markdown, expected: "\", 'md', null, {"),
        (content: "let x = 1", fileType: FileType.code(language: "swift"), expected: "\", 'code', \"swift\", {"),
        (content: "a,b\n1,2", fileType: FileType.csv(delimiter: ","), expected: "\", 'csv', \",\", {"),
        (content: "a\tb\n1\t2", fileType: FileType.csv(delimiter: "\t"), expected: "\", 'csv', \"\\t\", {"),
        (content: "graph TD", fileType: FileType.mmd, expected: "\", 'mmd', null, {"),
        (content: "<svg></svg>", fileType: FileType.svg, expected: "\", 'svg', null, {"),
        (content: "<html></html>", fileType: FileType.html, expected: "\", 'html', null, {"),
        (
            content: "base64data", fileType: FileType.image(mimeType: "image/png"),
            expected: "\", 'image', \"image\\/png\", {"
        ),
        (content: "base64data", fileType: FileType.pdf, expected: "\", 'pdf', null, {"),
    ])
    func renderScriptArgumentsByFileType(content: String, fileType: FileType, expected: String) throws {
        let script = try #require(Self.renderScript(content, fileType))
        #expect(script.contains(expected))
        #expect(script.hasSuffix("})"))
    }

    @Test("表示オプションは render と同じ呼び出しに JSON で載り、nil の項目は省かれる")
    func renderScriptCarriesOptionsSnapshot() throws {
        let options = ViewerRenderOptions(
            isSourceMode: true, showLineNumbers: true, diff: "+let s = \"</script>\"\n", diffLayout: .sideBySide,
            truncation: .init(isTruncated: true, lineCount: 5, failed: true),
            docURL: URL(fileURLWithPath: "/mock/a \"b\".md"), restoreScroll: .nan
        )

        let script = try #require(Self.renderScript("x", .markdown, options: options))

        #expect(script.contains(#""mode":"source""#))
        #expect(script.contains(#""lineNumbers":true"#))
        #expect(script.contains(#""diffLayout":"side-by-side""#))
        #expect(script.contains(#""truncation":{"failed":true,"isTruncated":true,"lineCount":5}"#))
        // 実在しないパス(/mock)は resolvingSymlinksInPath が書き換えないため出力が安定する
        #expect(script.contains(#""docPath":"\/mock\/a \"b\".md""#))
        // 非有限値は JSON にできないため先頭へ倒す(スナップショットごと送れなくならない)
        #expect(script.contains(#""restoreScroll":0"#))
        // 差分本文はユーザーが書いた内容を含むため JSON エスケープする
        #expect(!script.contains("</script>"))

        let bare = try #require(Self.renderScript("x", .markdown))
        #expect(!bare.contains("\"diff\""))
        #expect(!bare.contains("\"docPath\""))
        #expect(!bare.contains("\"restoreScroll\""))
    }

    @Test
    func initialZoomScriptEmbedsValue() {
        #expect(ViewerBridge.initialZoomScript(1.5) == "window._mmdInitialZoom = 1.5;")
    }

    @Test
    func systemFontSizeScriptEmbedsValue() {
        #expect(ViewerBridge.systemFontSizeScript(13.0) == "window._mmdSystemFontSize = 13;")
    }

    @Test("非有限値は不正な JS リテラルを吐かず null へフォールバックする")
    func nonFiniteScalarsFallBackToNull() {
        #expect(ViewerBridge.initialZoomScript(.nan) == "window._mmdInitialZoom = null;")
        #expect(ViewerBridge.systemFontSizeScript(.infinity) == "window._mmdSystemFontSize = null;")
    }

    @Test("applyZoomScript は倍率注入と _mmdInitZoom() 呼び出しを組み合わせる")
    func applyZoomScriptInjectsValueAndInvokesInit() {
        #expect(ViewerBridge.applyZoomScript(1.5) == "window._mmdInitialZoom = 1.5; _mmdInitZoom();")
    }

    @Test("revealLineScript は文書パスを JSON エスケープして埋め込み、0 以下の行は 1 に丸める")
    func revealLineScriptEmbedsPathAndClampsLine() {
        let request = LineRevealRequest(serial: 1, path: "/mock/a \"b\".md", line: 42)
        #expect(ViewerBridge.revealLineScript(request) == #"_mmdRevealLine("\/mock\/a \"b\".md", 42)"#)
        let zero = LineRevealRequest(serial: 2, path: "/a.md", line: 0)
        #expect(ViewerBridge.revealLineScript(zero) == #"_mmdRevealLine("\/a.md", 1)"#)
    }

    @Test("renameDocPathScript が新旧パスを JSON エスケープして埋め込む")
    func renameDocPathScriptEmbedsBothPaths() {
        #expect(
            ViewerBridge.renameDocPathScript(
                from: URL(fileURLWithPath: "/mock/a.md"), to: URL(fileURLWithPath: "/mock/b.md")
            ) == #"_mmdRenameDocPath("\/mock\/a.md", "\/mock\/b.md")"#
        )
    }

    @Test("ViewMode(isSourceMode:) が Bool をモードへ写す")
    func viewModeFromIsSourceMode() {
        #expect(ViewerBridge.ViewMode(isSourceMode: true) == .source)
        #expect(ViewerBridge.ViewMode(isSourceMode: false) == .rendered)
    }

    @Test("appendChunkScript は JSON エスケープされた appendChunk 呼び出しを生成する")
    func appendChunkScriptGeneratesCall() throws {
        let chunk = "line1\nline2\n\"quoted\""
        let script = try #require(
            ViewerBridge.appendChunkScript(
                chunk: chunk, fileType: .csv(delimiter: ","),
                truncation: .init(isTruncated: true, lineCount: 3, failed: false)
            )
        )
        #expect(script.hasPrefix("appendChunk("))
        #expect(script.contains(#"'csv', ",", {"failed":false,"isTruncated":true,"lineCount":3})"#))
        #expect(!script.contains("\n"))
    }

    @Test("フォントファミリーは JSON エスケープして注入する")
    func monoFontFamilyEscapes() {
        #expect(ViewerBridge.monoFontFamilyScript("SF Mono") == "window._mmdMonoFontFamily = \"SF Mono\";")
    }

    @Test("ファミリー nil のときは空文字を注入する")
    func monoFontFamilyNilIsEmpty() {
        #expect(ViewerBridge.monoFontFamilyScript(nil) == "window._mmdMonoFontFamily = \"\";")
    }

    @Test("引用符を含むフォント名でも壊れない（エスケープされる）")
    func monoFontFamilyWithQuote() {
        #expect(ViewerBridge.monoFontFamilyScript("a\"b") == "window._mmdMonoFontFamily = \"a\\\"b\";")
    }

    @Test("コードフォントサイズを pt 値として注入する")
    func codeFontSizeScriptEmitsPoints() {
        #expect(ViewerBridge.codeFontSizeScript(11) == "window._mmdCodeFontSize = 11;")
    }

    @Test("hostFeaturesScript が window._mmdHostFeatures への代入文を生成する")
    func hostFeaturesScriptAssignsHostFeaturesGlobal() throws {
        let script = ViewerBridge.hostFeaturesScript(
            loadMore: true, spaceScroll: false, referenceActivation: false
        )

        #expect(script.hasPrefix("window._mmdHostFeatures = "))
        #expect(script.hasSuffix(";"))

        let jsonPart = script
            .replacingOccurrences(of: "window._mmdHostFeatures = ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Bool])
        #expect(decoded["loadMore"] == true)
        #expect(decoded["spaceScroll"] == false)
        #expect(decoded["referenceActivation"] == false)
    }

    @Test("hostFeaturesScript は全機能有効の指定をそのまま反映する")
    func hostFeaturesScriptReflectsAllEnabled() throws {
        let script = ViewerBridge.hostFeaturesScript(
            loadMore: true, spaceScroll: true, referenceActivation: true
        )

        let jsonPart = script
            .replacingOccurrences(of: "window._mmdHostFeatures = ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Bool])
        #expect(decoded["loadMore"] == true)
        #expect(decoded["spaceScroll"] == true)
        #expect(decoded["referenceActivation"] == true)
    }

    @Test("bannerStringsScript が window._mmdBannerStrings への代入文を生成する")
    func bannerStringsScriptAssignsBannerStringsGlobal() {
        let script = ViewerBridge.bannerStringsScript()
        #expect(script.hasPrefix("window._mmdBannerStrings = "))
        #expect(script.hasSuffix(";"))
    }

    /// PlainFunction から導出される呼び出しスクリプト定数の実値を固定する
    /// (JS 側の関数名と 1 文字単位で対応していることの回帰防止)。
    @Test("引数なし呼び出しスクリプト定数が固定の文字列である")
    func plainCallScriptsAreFixedStrings() {
        #expect(ViewerBridge.zoomInScript == "_mmdZoomIn()")
        #expect(ViewerBridge.zoomOutScript == "_mmdZoomOut()")
        #expect(ViewerBridge.zoomResetScript == "_mmdZoomReset()")
        #expect(ViewerFindBridge.findNextScript == "_mmdBarNextIfOpen()")
        #expect(ViewerFindBridge.findPrevScript == "_mmdBarPrevIfOpen()")
        #expect(
            ViewerBridge.currentScrollPositionScript
                == "(function() { var el = _mmdScrollTarget(); return el ? el.scrollTop : 0; })()"
        )
    }

    @Test("findOptionsChanged のメッセージ名が固定値である")
    func findOptionsChangedRawValueIsFixed() {
        #expect(ViewerBridgeMessage.findOptionsChanged.rawValue == "findOptionsChanged")
    }

    @Test("initialFindOptionsScript がトグル値を埋め込む")
    func initialFindOptionsScriptEmbedsValues() throws {
        let options = ViewerFindBridge.FindOptions(caseSensitive: true, wholeWord: false, useRegex: true)
        let script = ViewerFindBridge.initialFindOptionsScript(options)

        #expect(script.hasPrefix("window._mmdInitialFindOptions = "))
        #expect(script.hasSuffix(";"))

        let jsonPart = script
            .replacingOccurrences(of: "window._mmdInitialFindOptions = ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Bool])
        #expect(decoded["caseSensitive"] == true)
        #expect(decoded["wholeWord"] == false)
        #expect(decoded["useRegex"] == true)
    }

    @Test("findStringsScript が window._mmdFindStrings への代入文を生成する")
    func findStringsScriptAssignsFindStringsGlobal() {
        let script = ViewerFindBridge.findStringsScript()

        #expect(script.hasPrefix("window._mmdFindStrings = "))
        #expect(script.hasSuffix(";"))
    }

    @Test("resolveReferences のメッセージ名が固定値である")
    func resolveReferencesRawValueIsFixed() {
        #expect(ViewerBridgeMessage.resolveReferences.rawValue == "resolveReferences")
    }

    @Test("applyResolvedReferencesScript が _mmdApplyResolvedReferences 呼び出しを組み立てる")
    func applyResolvedReferencesScriptBuildsCallWithResolutions() throws {
        let script = ViewerBridge.applyResolvedReferencesScript(["docs/a.md": "/repo/docs/a.md"])

        #expect(script.hasPrefix("_mmdApplyResolvedReferences("))
        #expect(script.hasSuffix(")"))

        let jsonPart = String(script.dropFirst("_mmdApplyResolvedReferences(".count).dropLast())
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
        #expect(decoded == ["docs/a.md": "/repo/docs/a.md"])
    }

    @Test("applyResolvedReferencesScript は空の解決結果でも空オブジェクトを生成する")
    func applyResolvedReferencesScriptHandlesEmptyResolutions() {
        #expect(ViewerBridge.applyResolvedReferencesScript([:]) == "_mmdApplyResolvedReferences({})")
    }

    @Test("findStringsScript が全キーを含む妥当な JSON を生成する")
    func findStringsScriptProducesValidJSONWithAllKeys() throws {
        let script = ViewerFindBridge.findStringsScript()

        let jsonPart = script
            .replacingOccurrences(of: "window._mmdFindStrings = ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: String]
        )

        let expectedKeys = [
            "placeholder", "previous", "next", "matchCase",
            "matchWholeWord", "useRegularExpression", "close", "withinDisplayedRange",
        ]
        for key in expectedKeys {
            #expect(decoded[key]?.isEmpty == false)
        }
    }
}

/// 見出しジャンプのレベル注入。空配列（全 OFF）と非配列（既定へ落ちる）の区別が
/// 契約なので、ViewerBridgeTests から分けて置く（type_body_length 回避も兼ねる）。
struct ViewerBridgeJumpLevelsTests {
    @Test("initialJumpLevelsScript は保存値をそのまま注入する（空配列も尊重される）")
    func initialJumpLevelsScriptInjectsStoredValue() {
        #expect(
            ViewerJumpBridge.initialJumpLevelsScript(HeadingJumpLevels(levels: [1, 3]))
                == "window._mmdInitialJumpLevels = [\"h1\",\"h3\"];"
        )
        #expect(
            ViewerJumpBridge.initialJumpLevelsScript(HeadingJumpLevels(levels: []))
                == "window._mmdInitialJumpLevels = [];"
        )
    }
}
