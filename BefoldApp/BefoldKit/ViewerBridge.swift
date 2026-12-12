import Foundation

/// Swift → JS 方向のブリッジ契約(関数名・グローバル変数への注入スクリプト)を集約する。
/// ここの文字列を変更する場合は viewer.html 側の定義とあわせて変更すること
/// (整合性は ViewerBridgeTests がソースを読んで検証する)。
///
/// 逆方向(JS → Swift の postMessage メッセージ名・ペイロードキー)は
/// `ViewerBridgeMessage`、描画のたびに渡す表示オプションは `ViewerRenderOptions`、検索バーとジャンプバーの
/// 契約は `ViewerFindBridge` / `ViewerJumpBridge` が持つ。
public enum ViewerBridge {
    /// Swift から引数なしで呼び出す JS 関数。呼び出しスクリプト文字列と、JS 側の定義
    /// トークン(存在検証に使う)をこの 1 箇所から導出し、生リテラルの二重管理をなくす。
    public enum PlainFunction: String, CaseIterable, Sendable {
        case zoomIn = "_mmdZoomIn"
        case zoomOut = "_mmdZoomOut"
        case zoomReset = "_mmdZoomReset"
        /// 注入済みの _mmdInitialZoom を読んで即時反映する(applyZoomScript が使う)。
        case initZoom = "_mmdInitZoom"
        /// スクロール対象要素を返す(currentScrollPositionScript が使う)。
        case scrollTarget = "_mmdScrollTarget"
        /// 開いているバー(検索かジャンプ)の前後移動(⌘G / ⇧⌘G / TASK-485.34)。
        /// どちらへ振り分けるかは JS 側(bar-mode.ts)だけが決める。
        case barNextIfOpen = "_mmdBarNextIfOpen"
        case barPrevIfOpen = "_mmdBarPrevIfOpen"
        /// 注入済みの等幅フォント設定を読んで CSS 変数へ反映する(applyCodeFontScript が使う)。
        case initCodeFont = "_mmdInitCodeFont"
        /// 注入済みの数値表示設定を読んで**現在の文書を描き直す**
        /// (applyCsvNumberFormatScript が使う)。CSS 変数を書くだけで済む
        /// initCodeFont と違い、桁区切りと ▲ 表記はセルの HTML 文字列そのものを
        /// 変えるため、再描画なしには反映できない。
        case initCsvNumberFormat = "_mmdInitCsvNumberFormat"

        /// `_mmdZoomIn()` 形式の呼び出しスクリプト。
        public var callScript: String {
            "\(rawValue)()"
        }

        /// JS 側にこの関数が実在することを検証するための定義トークン。
        public var definitionToken: String {
            "function \(rawValue)()"
        }
    }

    public static let zoomInScript = PlainFunction.zoomIn.callScript
    public static let zoomOutScript = PlainFunction.zoomOut.callScript
    public static let zoomResetScript = PlainFunction.zoomReset.callScript

    /// ロード時にファイル毎の初期倍率を注入するスクリプト。
    public static func initialZoomScript(_ zoom: Double) -> String {
        assignGlobalScript("window._mmdInitialZoom", zoom, fallback: defaultingFallback)
    }

    /// 表示中ファイルの切り替え時などに、保存済み倍率を注入し直して即時反映する
    /// スクリプト。viewer.html 側は _mmdInitZoom() が _mmdInitialZoom を読んで適用する。
    public static func applyZoomScript(_ zoom: Double) -> String {
        initialZoomScript(zoom) + " \(PlainFunction.initZoom.callScript);"
    }

    /// ロード時にシステム本文フォントサイズ(pt)を注入するスクリプト。
    /// viewer.html 側は _mmdInitFontSize() が読んで CSS 変数へ反映する。
    public static func systemFontSizeScript(_ size: Double) -> String {
        assignGlobalScript("window._mmdSystemFontSize", size, fallback: defaultingFallback)
    }

    /// ロード時に等幅フォントファミリー名を注入するスクリプト。JSONEncoder で
    /// エスケープし、JS インジェクションを防ぐ。nil は空文字として注入する
    /// (viewer.html 側はこれをシステム既定へのフォールバックとして扱う)。
    public static func monoFontFamilyScript(_ family: String?) -> String {
        assignGlobalScript("window._mmdMonoFontFamily", family ?? "", fallback: "\"\"")
    }

    /// ロード時にコードフォントサイズ(pt)を注入するスクリプト。nil は未カスタマイズを表す
    /// null を注入し、viewer.html 側で CSS 変数 --mmd-code-font-size を未設定のままにする
    /// (calc(本文*0.75) フォールバックへ委ね、アクセシビリティ文字サイズに追従する)。
    public static func codeFontSizeScript(_ points: Double?) -> String {
        assignGlobalScript("window._mmdCodeFontSize", points, fallback: defaultingFallback)
    }

    /// 表示中ファイルの切り替え時などに、等幅フォント設定を注入し直して即時反映する
    /// スクリプト。viewer.html 側は _mmdInitCodeFont() が注入値を読んで CSS 変数へ反映する。
    public static func applyCodeFontScript(family: String?, points: Double?) -> String {
        monoFontFamilyScript(family) + " " + codeFontSizeScript(points) + " "
            + PlainFunction.initCodeFont.callScript + ";"
    }

    /// render(content, type, lang, options) 呼び出しを組み立てる。
    /// content と options は JSONEncoder でエスケープし、JS インジェクションを防ぐ。
    /// lang は FileType.renderLangArgument が返す固定文字列
    /// (.code の言語名 / .csv の区切り文字 / .image の MIME タイプ)か null。
    /// エンコードに失敗した場合は nil(呼び出し側は何もしない)。
    ///
    /// 種別は `FileType` ではなく JS のトークンで受ける。拡張子から決まらない描画形
    /// (XSLT 変換表示 = `ViewerXSLTBridge.renderType`)があるため。**`FileType` に case を
    /// 足す形にしないこと** —— そうすると、表示モード・チャンク可否・capabilities・
    /// QuickLook 対象集合といった「拡張子から決まる問い」に、答えを持たない値が混ざる。
    public static func renderScript(
        content: String, type: String, lang: String?, options: ViewerRenderOptions
    ) -> String? {
        callScript(function: "render", content: content, type: type, lang: lang, extra: options)
    }

    /// render() の完了を待つ `callAsyncJavaScript` 用の関数本体を組み立てる。
    /// render は async 関数で内部の mermaid 描画完了まで await 済みのため、
    /// 返る Promise の解決がそのまま描画完了になる(JS 側に完了通知の仕組みを
    /// 足す必要がない)。1 回描画ホスト(QuickLook 拡張)が使う。
    ///
    /// requestAnimationFrame でペイントまで待つことはしない。rAF はウィンドウに
    /// 載っていない WebView では発火しないため、待つと描画完了を検知できず
    /// 常にタイムアウトまで待たされる。DOM 更新の完了までを完了とみなす。
    public static func awaitRenderScript(
        content: String, type: String, lang: String?, options: ViewerRenderOptions
    ) -> String? {
        guard let call = renderScript(content: content, type: type, lang: lang, options: options) else {
            return nil
        }
        return "await \(call);"
    }

    /// fn(content, type, lang, extra) 形式の JS 呼び出しを組み立てる共通実装。
    /// render と appendChunk が委譲する。lang が無ければ null を渡す。
    private static func callScript(
        function: String, content: String, type: String, lang: String?, extra: some Encodable
    ) -> String? {
        guard let contentLiteral = jsonLiteral(content), let extraLiteral = jsonLiteral(extra),
              let langLiteral = jsonLiteral(lang)
        else { return nil }
        return "\(function)(\(contentLiteral), '\(type)', \(langLiteral), \(extraLiteral))"
    }

    /// Encodable 値を JSON リテラル文字列へ変換する(JS へ埋め込む際の
    /// 共通処理)。エンコードに失敗した場合は nil。
    static func jsonLiteral(_ value: some Encodable) -> String? {
        // キーの順を固定する。辞書順でないと、同じ値から組んだスクリプトが呼ぶたびに変わり、
        // 比較やログが読めなくなる。
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let jsonData = try? encoder.encode(value) else { return nil }
        return String(data: jsonData, encoding: .utf8)
    }

    /// エンコード失敗時のフォールバック（既定値へ落とす）。JS 側はいずれのグローバルも
    /// 「未注入・null なら既定値」と解釈するため、null を入れれば既定へ落ちる
    /// (Double は NaN/Infinity で JSONEncoder が失敗しうるため実際に到達する)。
    /// 配列の注入でも空配列ではなくこれを使う。空配列は「ユーザーが全部 OFF にした」
    /// という別の意味を持つため、エンコード失敗をその状態へ縮退させてはならない。
    ///
    /// `private` にしていないのは、同じ BefoldKit 内の兄弟型(ViewerCsvBridge / ViewerFindBridge / ViewerJumpBridge)からも
    /// 使うため。Swift の private はファイルスコープなので、別ファイルからは見えない。
    /// **BefoldKit の外からは使わないこと**(公開面は各 *Script 関数)。
    static let defaultingFallback = "null"

    /// `global = <JSON>;` 形式のグローバル代入スクリプトを組み立てる。
    /// JS へ値を注入する経路はすべてこれを通し、JSON エンコードによる
    /// エスケープを必ず経由させる(インジェクション対策の単一経路)。
    /// エンコードに失敗した場合は `fallback`(既定は空オブジェクト `{}`)を入れる。
    ///
    /// `private` にしていない理由は defaultingFallback と同じ(兄弟型    /// から使うため)。**BefoldKit の外からは使わないこと**。
    static func assignGlobalScript(
        _ global: String, _ value: some Encodable, fallback: String = "{}"
    ) -> String {
        "\(global) = \(jsonLiteral(value) ?? fallback);"
    }

    /// 指定行をソース表示の先頭へ出す要求を JS 側へ渡すスクリプト。JS 側は文書パスつきで保留し、
    /// 描画・追記・読み込み状態の変化のたびに満たせるか試す(reveal-line.ts)。
    /// 行は 1 以上に丸める(0 や負の値は先頭行として扱う)。
    public static func revealLineScript(_ request: LineRevealRequest) -> String? {
        guard let path = jsonLiteral(request.path) else { return nil }
        return "_mmdRevealLine(\(path), \(max(request.line, 1)))"
    }

    /// ファイルの rename / move を JS 側の文書パスへ追随させるスクリプト。
    /// DOM は同一文書のまま名前だけが変わるため、render を経ずに即時差し替える。
    /// JS 側は現在値・予告値のうち from に一致するものだけを to へ書き換える
    /// (不一致 = 別文書へ切替中なら何もしない)。
    public static func renameDocPathScript(from oldURL: URL, to newURL: URL) -> String {
        guard let fromPath = jsonLiteral(oldURL.normalizedPathKey),
              let toPath = jsonLiteral(newURL.normalizedPathKey)
        else { return ";" }
        return "_mmdRenameDocPath(\(fromPath), \(toPath))"
    }

    /// 現在のスクロール位置(scrollTop)を同期的に取得するスクリプト。ファイル/モード
    /// 切替直前に、退場側の正確な位置を明示的なキー(旧 URL・旧モード)へ保存するために使う
    /// (詳細は ViewerWindowController.saveScrollPositionBeforeTransition 参照)。
    public static let currentScrollPositionScript =
        "(function() { var el = \(PlainFunction.scrollTarget.callScript); " +
        "return el ? el.scrollTop : 0; })()"

    /// レンダリング表示とソース表示の切り替えモード。
    public enum ViewMode: String, Sendable, Encodable {
        case rendered
        case source

        /// ソース表示中かどうかの Bool からモードを決める。アプリ側の状態(store.isSourceMode や
        /// 描画済みミラー)は Bool で持つため、その写像をここ 1 箇所に集約する。
        public init(isSourceMode: Bool) {
            self = isSourceMode ? .source : .rendered
        }
    }

    /// 解決結果(書かれたパス -> 解決済み絶対パス。未解決は含めない)を JS へ適用する
    /// スクリプトを組み立てる。viewer.html 側は _mmdApplyResolvedReferences() が受け取り、
    /// 収録されたパスだけをリンク化する。
    public static func applyResolvedReferencesScript(_ resolutions: [String: String]) -> String {
        "_mmdApplyResolvedReferences(\(jsonLiteral(resolutions) ?? "{}"))"
    }

    /// ロード時にホスト機能フラグを JS 側へ注入するスクリプト。
    /// viewer.html 側は window._mmdHostFeatures(未注入時は全機能有効扱い)を読み、
    /// Load More ボタンの表示可否・Space キーでのページスクロール可否・リンク/パス参照
    /// クリック時の referenceActivated postMessage 可否を切り替える。
    /// 3 つとも呼び出し側の明示指定を必須にする(デフォルト値を置くと、指定漏れが
    /// 「全機能有効」に落ちて抑止が黙って効かなくなる。実際 spaceScroll が渡されず
    /// QuickLook で Space の抑止が一度も効いていなかった)。
    public static func hostFeaturesScript(
        loadMore: Bool, spaceScroll: Bool, referenceActivation: Bool
    ) -> String {
        let features: [String: Bool] = [
            "loadMore": loadMore,
            "spaceScroll": spaceScroll,
            "referenceActivation": referenceActivation,
        ]
        return assignGlobalScript("window._mmdHostFeatures", features)
    }

    /// appendChunk(content, type, lang, truncation) 呼び出しを組み立てる。段階読み込みの
    /// 状態は追記と同じ呼び出しで渡す(JS は追記の前にバナー等へ反映する)。
    /// content は JSONEncoder でエスケープし、JS インジェクションを防ぐ。
    /// エンコードに失敗した場合は nil(呼び出し側は何もしない)。
    public static func appendChunkScript(
        chunk: String, fileType: FileType, truncation: ViewerRenderOptions.Truncation
    ) -> String? {
        callScript(
            function: "appendChunk", content: chunk, type: fileType.jsValue,
            lang: fileType.renderLangArgument, extra: truncation
        )
    }

    /// ロード時にバナーのローカライズ済み文字列を JS 側へ注入するスクリプト。
    /// viewer.html 側は _mmdSetTruncated()(render / appendChunk が読み込み状態を反映するときに呼ぶ)が window._mmdBannerStrings を読んで表示する。
    public static func bannerStringsScript(bundle: Bundle = .befoldKitResources) -> String {
        let strings: [String: String] = [
            "showing": String(localized: "banner.showing", bundle: bundle),
            "loadMore": String(localized: "banner.loadMore", bundle: bundle),
            "loadError": String(localized: "banner.loadError", bundle: bundle),
        ]
        return assignGlobalScript("window._mmdBannerStrings", strings)
    }

    /// ロード時に画像まわりのローカライズ済み文字列を JS 側へ注入するスクリプト。
    /// viewer 側は replaceRemoteImages() が window._mmdImageStrings を読んで
    /// ブロックしたリモート画像の代替表示に使う(TASK-526)。
    public static func imageStringsScript(bundle: Bundle = .befoldKitResources) -> String {
        let strings: [String: String] = [
            "blockedRemote": String(localized: "image.blockedRemote", bundle: bundle),
        ]
        return assignGlobalScript("window._mmdImageStrings", strings)
    }

    /// バーのモード名。bar-mode.ts の `MODES` と一致していなければならない
    /// （`ViewerBridgeContractTests` が集合の一致と、各モードの訳の存在を検査する）。
    /// `DocumentJumpKind` は本体アプリ側にあり BefoldKit から参照できないため、ここで持つ。
    public static let barModes = ["search", "heading", "changeBlock", "functionDefinition"]

    private struct UIStrings: Encodable {
        let modes: [String: String]
        let zoomOut: String
        let zoomReset: String
        let zoomIn: String
        let csvResizeColumn: String
        let csvResizeHint: String
        let csvScrollHorizontally: String
        let frontMatter: String
    }

    /// ロード時に表示モード・Mermaid 個別ズーム・CSV 操作・Markdown のフロントマターの文言を注入する。
    /// モード名は `viewer.mode.<モード名>` から引く。キーが無ければキー文字列そのものが入る。
    public static func uiStringsScript(bundle: Bundle = .befoldKitResources) -> String {
        let modes = Dictionary(uniqueKeysWithValues: barModes.map { mode in
            (mode, bundle.localizedString(forKey: "viewer.mode.\(mode)", value: nil, table: nil))
        })
        let strings = UIStrings(
            modes: modes,
            zoomOut: String(localized: "viewer.diagram.zoomOut", bundle: bundle),
            zoomReset: String(localized: "viewer.diagram.zoomReset", bundle: bundle),
            zoomIn: String(localized: "viewer.diagram.zoomIn", bundle: bundle),
            csvResizeColumn: String(localized: "viewer.csv.resizeColumn", bundle: bundle),
            csvResizeHint: String(localized: "viewer.csv.resizeHint", bundle: bundle),
            csvScrollHorizontally: String(localized: "viewer.csv.scrollHorizontally", bundle: bundle),
            frontMatter: String(localized: "viewer.markdown.frontMatter", bundle: bundle)
        )
        return assignGlobalScript("window._mmdUIStrings", strings)
    }
}
