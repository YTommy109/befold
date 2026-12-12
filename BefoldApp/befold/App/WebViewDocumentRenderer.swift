import AppKit
import BefoldKit
import BefoldRenderKit
import WebKit

/// `DocumentRendering` の WKWebView 実装(ADR 0002 段 4 の adapter)。
///
/// WebView の生存確認・ViewerBridge の JS 文字列・直接 HTML モードでの pageZoom 操作という
/// 「どう実現するか」をここに閉じる。呼び出し側は意図だけを伝える。
@MainActor
final class WebViewDocumentRenderer: DocumentRendering {
    private let webViewProxy: WebViewProxy
    /// 倍率の刻みと上下限。直接 HTML モードでは viewer.js を介さず自前で計算する。
    private let zoomStep: Double
    private let minZoom: Double
    private let maxZoom: Double
    private let defaultZoom: Double

    init(
        webViewProxy: WebViewProxy,
        zoomStep: Double = ZoomStore.zoomStep,
        minZoom: Double = ZoomStore.minZoom,
        maxZoom: Double = ZoomStore.maxZoom,
        defaultZoom: Double = ZoomStore.defaultZoom
    ) {
        self.webViewProxy = webViewProxy
        self.zoomStep = zoomStep
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.defaultZoom = defaultZoom
    }

    var isDirectHTMLMode: Bool {
        webViewProxy.isDirectHTMLMode
    }

    func applyZoom(_ zoom: Double) {
        send(ViewerBridge.applyZoomScript(zoom), label: "applyZoom")
    }

    /// 窓のライブ値を更新してから JS へ送る（読み直し時の注入値もこれで追従する = #813）。
    /// WebView 生成前は renderer 未接続で no-op（生成時に保存値が入る）。
    func applyCodeFont(family: String?, points: Double?) {
        webViewProxy.renderer?.surfaceSettings.applyCodeFont(family: family, points: points)
    }

    func applyCsvNumberFormat(grouping: Bool, negativeStyle: CsvNegativeStyle) {
        webViewProxy.renderer?.surfaceSettings.applyCsvNumberFormat(
            grouping: grouping, negativeStyle: negativeStyle
        )
    }

    func changeZoom(_ change: ZoomChange) -> Double? {
        guard let webView = webViewProxy.webView else { return nil }
        guard isDirectHTMLMode else {
            send(script(for: change), label: "changeZoom")
            return nil
        }
        let newZoom = directHTMLZoom(for: change, current: webView.pageZoom)
        webView.pageZoom = newZoom
        return newZoom
    }

    func focusSurface() {
        webViewProxy.focusSurface()
    }

    func toggleFind() {
        send(ViewerJumpBridge.toggleBarModeScript(mode: "search"), label: "toggleFind")
    }

    func findNext() {
        send(ViewerFindBridge.findNextScript, label: "findNext")
    }

    func findPrevious() {
        send(ViewerFindBridge.findPrevScript, label: "findPrevious")
    }

    func toggleJump(kind: DocumentJumpKind) {
        send(ViewerJumpBridge.toggleBarModeScript(mode: kind.rawValue), label: "toggleJump")
    }

    /// 文字列へ落とすのは `toggleJump(kind:)` と同じくこの JS 境界だけ。順序を安定させるため
    /// `allCases` の並びで送る(集合のままだと呼び出しごとに順序が変わり、
    /// 送信スクリプトの比較やログが読みにくくなる)。
    func applyJumpAvailability(_ kinds: Set<DocumentJumpKind>) {
        let ordered = DocumentJumpKind.allCases.filter { kinds.contains($0) }.map(\.rawValue)
        send(ViewerJumpBridge.jumpAvailabilityScript(kinds: ordered), label: "applyJumpAvailability")
    }

    func printDocument(over window: NSWindow?, jobTitle: String) {
        guard let window, let webView = webViewProxy.webView else { return }
        let printInfo = NSPrintInfo()
        printInfo.horizontalPagination = .automatic
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = false
        let operation = webView.printOperation(with: printInfo)
        // WKWebView の printOperation はビューのフレームが zero のままだと
        // 白紙になるため、印刷対象の用紙サイズを明示する
        operation.view?.frame = NSRect(origin: .zero, size: printInfo.paperSize)
        operation.jobTitle = jobTitle
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    func currentScrollPosition(_ completion: @escaping (Double) -> Void) {
        send(ViewerBridge.currentScrollPositionScript, label: "currentScrollPosition") { result in
            guard let position = (result as? NSNumber)?.doubleValue else { return }
            completion(position)
        }
    }

    /// viewer.html の面は回転を持たない。**能力側で塞いであるのでここへは来ない**
    /// (`canRotate` が PDF のときだけ true)。押せるのに何も起きない形を作らない
    /// ための約束であり、no-op で握り潰すためのものではない(TASK-564.5)。
    func rotate(byDegrees _: Int) {}

    var currentRotation: Int {
        0
    }

    func noteRename(from oldURL: URL, to newURL: URL) {
        // ミラーの差し替えと JS 側文書パスの差し替えを 1 つの同期区間で行うため、
        // JS 文字列をここで組まず ViewerRenderer に委ねる(片方だけ写すと、リネーム
        // 再描画の扱いと保存キーが食い違う)。WebView 生成前は renderer 未接続で no-op。
        webViewProxy.renderer?.handleRename(from: oldURL, to: newURL)
    }

    // MARK: - Private

    /// 評価の唯一の口（`ViewerScriptPort`）へ渡す。viewer.html の準備前は準備完了まで保留し、
    /// 失敗はログに残す。WebView の生成前・破棄後は renderer が無いので無視する。
    private func send(_ script: String, label: String, onResult: ((Any?) -> Void)? = nil) {
        webViewProxy.renderer?.scripts.send(script, label: label, onResult: onResult)
    }

    private func script(for change: ZoomChange) -> String {
        switch change {
        case .zoomIn: ViewerBridge.zoomInScript
        case .zoomOut: ViewerBridge.zoomOutScript
        case .reset: ViewerBridge.zoomResetScript
        }
    }

    private func directHTMLZoom(for change: ZoomChange, current: Double) -> Double {
        switch change {
        case .zoomIn: min(maxZoom, current + zoomStep)
        case .zoomOut: max(minZoom, current - zoomStep)
        case .reset: defaultZoom
        }
    }
}
