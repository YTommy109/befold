@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// Swift↔JS ブリッジ契約を、同梱 JS/HTML のソースを読んで検証するテスト群。
///
/// 関数名・メッセージ名・ペイロードキー・定数値は Swift 側と JS 側の双方に現れるため、
/// 片側だけ変更しても実行時まで気づけない。ここでソースを機械的に走査して突合し、
/// ドリフトをビルド時に落とす。ViewerBridge の文字列生成そのものの検証は
/// ViewerBridgeTests が担う。
@Suite
struct ViewerBridgeContractTests {
    // MARK: - 関数名・メッセージ名

    /// ViewerBridge が参照する JS 関数・メッセージ名が viewer.html / viewer-bundle.js に
    /// 実在することをリポジトリ内のソースを読んで検証する(ブリッジ契約のドリフト検知)。
    /// インライン <script> は CSP の script-src から 'unsafe-inline' を除去する
    /// ために viewer-bundle.js へ外部化したため、
    /// 両ファイルの内容を連結して検証する(どちらに定義があっても検知できる)。
    @Test("ViewerBridge の関数名が viewer.html / viewer-bundle.js に定義されている")
    func bridgeFunctionsExistInViewerHTML() throws {
        let viewerHTML = try String(contentsOf: ViewerBridgeContractSupport.resourceURL("viewer.html"), encoding: .utf8)
        let html = try viewerHTML + ViewerBridgeContractSupport.viewerBundleSource()

        // 引数なし呼び出し(_mmd*())は ViewerBridge.PlainFunction が単一情報源なので、
        // 手書きの列挙ではなく allCases を反復して照合する(定数追加時の照合漏れを防ぐ)。
        for function in ViewerBridge.PlainFunction.allCases {
            #expect(
                html.contains(function.definitionToken),
                "JS 側に \(function.definitionToken) の定義がない"
            )
        }

        #expect(ViewerBridgeContractSupport.definesFunction(html, "render", parameterCount: 4))
        // 引数を取るため PlainFunction には載せられない入口。契約テストの網から
        // 外れるので、ここで明示的に定義の存在を確かめる(TASK-485.1)。
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdToggleBarMode", parameterCount: 1))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdApplyJumpAvailability", parameterCount: 1))
        #expect(html.contains("_MSG_ZOOM_CHANGED = \"\(ViewerBridgeMessage.zoomChanged.rawValue)\""))
        #expect(html.contains("_MSG_REFERENCE_ACTIVATED = \"\(ViewerBridgeMessage.referenceActivated.rawValue)\""))
        #expect(html.contains("_MSG_FIND_OPTIONS_CHANGED = \"\(ViewerBridgeMessage.findOptionsChanged.rawValue)\""))
        #expect(html.contains("_MSG_LOAD_MORE_LINES = \"\(ViewerBridgeMessage.loadMoreLines.rawValue)\""))
        #expect(html.contains("_MSG_RESOLVE_REFERENCES = \"\(ViewerBridgeMessage.resolveReferences.rawValue)\""))
        // 表示時解決: JS が候補を集めて要求する側(_mmdResolveReferences)と、
        // Swift の応答を適用する側(applyResolvedReferencesScript が呼ぶ関数)の両方を確認する。
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdResolveReferences", parameterCount: 0))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdApplyResolvedReferences", parameterCount: 1))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdPostMessage", parameterCount: 2))
        #expect(html.contains("_mmdPostMessage(_MSG_ZOOM_CHANGED,"))
        #expect(html.contains("window._mmdInitialZoom"))
        #expect(html.contains("window._mmdSystemFontSize"))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdLoadMore", parameterCount: 0))
        #expect(html.contains("window._mmdBannerStrings"))
        #expect(html.contains("window._mmdHostFeatures"))
        #expect(html.contains("isHostFeatureEnabled(window._mmdHostFeatures, \"loadMore\")"))
        #expect(html.contains("isHostFeatureEnabled(window._mmdHostFeatures, \"spaceScroll\")"))
        // referenceActivated/loadMoreLines の postMessage 発火は hostFeatures で
        // 多層防御する(Swift 側はハンドラ未登録、JS 側はここで呼び出し自体を抑止)。
        #expect(html.contains("isHostFeatureEnabled(window._mmdHostFeatures, \"referenceActivation\")"))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdRenameDocPath", parameterCount: 2))
        // _mmdCloseFind / _mmdLoadMore は Swift から呼ばない JS 内部専用の関数だが、
        // 検索バーの Esc・バナーのボタン配線が生きていることをここで確認する。
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdCloseFind", parameterCount: 0))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "_mmdFindRefresh", parameterCount: 1))
        #expect(html.contains("window._mmdInitialFindOptions"))
        #expect(html.contains("window._mmdFindStrings"))
        #expect(html.contains("window._mmdUIStrings"))
        #expect(ViewerBridgeContractSupport.definesFunction(html, "appendChunk", parameterCount: 4))
    }

    // MARK: - ペイロードキー

    @Test("JS の postMessage ペイロードキーが ViewerBridge の宣言と一致する")
    func payloadKeysMatchDeclaration() throws {
        let sites = try ViewerBridgeContractSupport.objectPayloadSites()
        #expect(!sites.isEmpty, "viewer-bundle.js からオブジェクト送信サイトを抽出できていない")

        for site in sites {
            let declared = ViewerBridgeMessage.payloadKeysByMessageName[site.messageName]
            #expect(
                declared != nil,
                "'\(site.messageName)' のペイロードキーが ViewerBridge に未宣言"
            )
            let mismatch = "'\(site.messageName)' のキーが不一致: "
                + "JS=\(site.payloadKeys.sorted()) Swift=\((declared ?? []).sorted())"
            #expect(declared == site.payloadKeys, "\(mismatch)")
        }
    }

    @Test("ViewerBridge が宣言する全メッセージが JS 側に送信サイトを持つ")
    func declaredMessagesHavePostSites() throws {
        let posted = try Set(ViewerBridgeContractSupport.objectPayloadSites().map(\.messageName))

        for messageName in ViewerBridgeMessage.payloadKeysByMessageName.keys {
            #expect(
                posted.contains(messageName),
                "'\(messageName)' の _mmdPostMessage 送信サイトが viewer-bundle.js にない"
            )
        }
    }

    // MARK: - 注入グローバルのキー

    /// bannerStringsScript が注入する各キーが viewer-bundle.js 側で `strings.<key>` として
    /// 読まれていることを検証する(タイポ時に英語文言へ静かに縮退するのを検知する)。
    @Test("bannerStrings の各キーが viewer-bundle.js で読み取られている")
    func bannerStringsKeysAreReadInJS() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let keys = try ViewerBridgeContractSupport.bridgeGlobalKeys(
            from: ViewerBridge.bannerStringsScript(), global: "window._mmdBannerStrings"
        )
        #expect(!keys.isEmpty)
        for key in keys {
            #expect(source.contains("strings.\(key)"), "banner キー '\(key)' が viewer-bundle.js で読まれていない")
        }
    }

    /// findStringsScript が注入する 8 キーが viewer-bundle.js 側で `strings.<key>` として
    /// 読まれていることを検証する。
    @Test("findStrings の各キーが viewer-bundle.js で読み取られている")
    func findStringsKeysAreReadInJS() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let keys = try ViewerBridgeContractSupport.bridgeGlobalKeys(
            from: ViewerFindBridge.findStringsScript(), global: "window._mmdFindStrings"
        )
        #expect(keys.count == 8)
        for key in keys {
            #expect(source.contains("strings.\(key)"), "find キー '\(key)' が viewer-bundle.js で読まれていない")
        }
    }

    @Test("uiStrings の各キーが viewer-bundle.js で読み取られている")
    func uiStringsKeysAreReadInJS() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let keys = try ViewerBridgeContractSupport.bridgeGlobalKeys(
            from: ViewerBridge.uiStringsScript(), global: "window._mmdUIStrings"
        )
        #expect(keys.count == 8)
        for key in keys {
            #expect(source.contains(".\(key)"), "UI キー '\(key)' が viewer-bundle.js で読まれていない")
        }
    }

    @Test("uiStringsScript が全キーを含む妥当な JSON を生成する")
    func uiStringsScriptProducesValidJSONWithAllKeys() throws {
        let script = ViewerBridge.uiStringsScript()

        let jsonPart = script
            .replacingOccurrences(of: "window._mmdUIStrings = ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let data = try #require(jsonPart.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        for key in [
            "zoomOut",
            "zoomReset",
            "zoomIn",
            "csvResizeColumn",
            "csvResizeHint",
            "csvScrollHorizontally",
            "frontMatter",
        ] {
            #expect((decoded[key] as? String)?.isEmpty == false)
        }
        let modes = try #require(decoded["modes"] as? [String: String])
        #expect(Set(modes.keys) == Set(ViewerBridge.barModes))
    }

    @Test("CSV 操作のラベル・ヒントが en/ja に訳されている")
    func csvResizeStringsAreLocalized() throws {
        let catalog = try LocalizableCatalog.load(bundle: .befoldKitResources)
        for key in ["viewer.csv.resizeColumn", "viewer.csv.resizeHint", "viewer.csv.scrollHorizontally"] {
            for lang in ["en", "ja"] {
                #expect(catalog[key]?[lang]?.isEmpty == false, "\(lang) に \(key) の訳が無い")
            }
        }
    }

    /// bar-mode.ts の MODES に足したモードが Swift のモード一覧と Localizable.xcstrings の
    /// 両方へ届いていることを検査する。漏れると viewer.html の静的な英語のまま黙って出る（TASK-631）。
    @Test("バーのモード一覧が JS の MODES と一致し、すべて en/ja に訳されている")
    func barModesMatchJSAndAreLocalized() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let line = try #require(source.firstMatch(of: /var MODES = \[([^\]]*)\]/))
        let jsModes = line.1.split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        #expect(Set(jsModes) == Set(ViewerBridge.barModes))

        // swift test では String Catalog が未コンパイルのため、解決結果ではなくカタログを直接読む
        let catalog = try LocalizableCatalog.load(bundle: .befoldKitResources)
        for mode in jsModes {
            let key = "viewer.mode.\(mode)"
            for lang in ["en", "ja"] {
                #expect(catalog[key]?[lang]?.isEmpty == false, "\(lang) に \(key) の訳が無い")
            }
        }
    }

    /// hostFeaturesScript が注入するキーが viewer-bundle.js 側で
    /// `isHostFeatureEnabled(window._mmdHostFeatures, "<key>")` として読まれていることを
    /// 検証する(TASK-432.4)。
    ///
    /// バナー・検索の文言と違い、ホスト機能フラグにはこの照合が無かった。キー名が
    /// 片側だけ変わると、JS は未指定のキーを読んで「有効」に縮退し(bridge.ts の
    /// isHostFeatureEnabled)、抑止が黙って効かなくなる。TypeScript 化で
    /// ViewerHostFeatures のキー名を JS 側にも手書きしたため、その手書きが
    /// Swift とずれたら落ちる形をここで用意する。
    ///
    /// 照合語に global 名を含めるのは、キー名だけで探すと別の注入(bannerStrings の
    /// "loadMore")に一致して誤って通るため。
    @Test("hostFeatures の各キーが viewer-bundle.js で読み取られている")
    func hostFeaturesKeysAreReadInJS() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let script = ViewerBridge.hostFeaturesScript(
            loadMore: true, spaceScroll: true, referenceActivation: true
        )
        let keys = try ViewerBridgeContractSupport.bridgeGlobalKeys(from: script, global: "window._mmdHostFeatures")
        #expect(keys.count == 3)
        for key in keys {
            #expect(
                source.contains("_mmdHostFeatures, \"\(key)\""),
                "hostFeatures キー '\(key)' が viewer-bundle.js で読まれていない"
            )
        }
    }

    /// 表示オプションは render() の第 4 引数でまとめて渡し、個別のセッターは持たない(TASK-946.3)。
    /// Swift が JSON に載せるキー名(プロパティ名)を JS が同じ名前で読んでいることも見る。
    /// 名前がずれると、JS 側は undefined を読んで既定の表示に落ち、どこでも落ちない。
    @Test("表示オプションのキーが render 側で読まれ、個別のセッターは残っていない")
    func renderOptionKeysAreReadInJS() throws {
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        let options = ViewerRenderOptions(
            isSourceMode: true, showLineNumbers: true, diff: "d", diffLayout: .inline,
            truncation: .init(isTruncated: true, lineCount: 1, failed: false),
            docURL: URL(fileURLWithPath: "/mock/a.md"), restoreScroll: 1
        )
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(options)) as? [String: Any]
        let keys = try #require(json).keys
        let truncationKeys = try #require(json?["truncation"] as? [String: Any]).keys
        #expect(keys.count == 7)
        for key in keys {
            #expect(source.contains("options.\(key)"), "表示オプション '\(key)' が JS で読まれていない")
        }
        for key in truncationKeys {
            #expect(source.contains("truncation.\(key)"), "読み込み状態 '\(key)' が JS で読まれていない")
        }
        for setter in [
            "setViewMode",
            "setLineNumbers",
            "setDiff",
            "setDiffLayout",
            "_mmdSetRenderDocPath",
            "_mmdSetRestoreScroll",
        ] {
            #expect(
                !ViewerBridgeContractSupport.definesFunction(source, setter, parameterCount: 1),
                "\(setter) が JS の入口として残っている"
            )
        }
    }

    /// FileType.jsValue が render() の分岐に対応していることを検証する。
    ///
    /// render() は type ではなく「描画形(shape)」で分岐する。type と表示モードから
    /// shape を決めるのは renderShape(viewer.js 由来)で、そこで写された名前が
    /// render() の分岐名になる(TASK-414)。この 2 段を両方見ないと、
    /// 種別を足したときに「shape へ写されたが描き手がいない」状態を見逃す。
    /// markdown('md' → 'markdown')は明示分岐を持たず else(既定)で処理されるため対象外。
    @Test("FileType.jsValue が render() の描画形分岐に対応している")
    func fileTypeJSValuesMatchRenderBranches() throws {
        // renderShape(viewer.js 由来)も render() の分岐(viewer-main.js 由来)も
        // 同じバンドルへまとまるため、1 つのソースを両方の照合に使う。
        let source = try ViewerBridgeContractSupport.viewerBundleSource()
        // jsValue → renderShape がレンダリング表示で返す描画形。
        let shapeByJSValue = [
            "mmd": "mmd", "svg": "svg", "html": "html", "csv": "csv-table",
            "image": "image", "code": "code",
        ]
        // .pdf は含めない。PDF は viewer.html を通らず PDFView が描くため、
        // render() に描画形の分岐を持たない(ADR 0009)。
        let fileTypes: [FileType] = [
            .mmd, .markdown, .svg, .html, .csv(delimiter: ","),
            .image(mimeType: "image/png"), .code(language: "swift"),
        ]
        for fileType in fileTypes {
            let value = fileType.jsValue
            if value == "md" { continue }
            let shape = try #require(shapeByJSValue[value], "jsValue '\(value)' の描画形が表に無い")
            #expect(source.contains("shape === \"\(shape)\""), "render() に shape === '\(shape)' 分岐がない")
        }
        // ソース表示だけが取る描画形も、描き手がいることを確かめる。
        #expect(source.contains("shape === \"csv-source\""), "render() に shape === 'csv-source' 分岐がない")
        #expect(source.contains("function renderShape("), "viewer-bundle.js に renderShape がない")
        // PDF の描画形が復活していないこと。JS 側へ戻すと、Swift が PDFView へ
        // 送る面と viewer が描く面の 2 つが同じファイルを描く状態になる(ADR 0009)。
        #expect(!source.contains("shape === \"pdf\""), "render() に PDF の分岐が残っている")
        #expect(!source.contains("pdf-body"), "viewer 側に PDF 用のクラスが残っている")
    }

    // MARK: - CSP・ズーム定数

    /// CSP の script-src に 'unsafe-inline' が残っていないことを検証する。
    /// アプリの JS は全て viewer-bundle.js 等の外部ファイルから読み込み、
    /// インライン <script> を使わない設計になったため、XSS がサニタイザ層を
    /// すり抜けても CSP がインライン script/イベントハンドラの実行をブロックできる。
    @Test("CSP の script-src から 'unsafe-inline' が削除されている")
    func cspScriptSrcHasNoUnsafeInline() throws {
        let html = try String(contentsOf: ViewerBridgeContractSupport.resourceURL("viewer.html"), encoding: .utf8)

        let cspLine = try #require(
            html.split(separator: "\n").first { $0.contains("Content-Security-Policy") }
        )
        let scriptSrcDirective = try #require(
            cspLine.split(separator: ";").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("script-src") }
        )
        #expect(!scriptSrcDirective.contains("unsafe-inline"))
        #expect(!html.contains("<script>\n"))
    }
}
