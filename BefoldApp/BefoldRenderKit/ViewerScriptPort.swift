import BefoldKit
import Foundation
import os

/// Swift → viewer.js の評価の**唯一の口**（TASK-946.2）。
///
/// `RenderSurface.evaluateScript` / `callScript` を呼んでよいのはこの型だけ
/// （`ViewerScriptPortGuardTests` がソースを走査して確かめる）。ここを通すと次の 2 つが揃う。
/// - **読み込みのゲート**: `send` は viewer.html の準備前なら準備完了まで保留する
///   （読み込み中のページへ評価すると、関数が未定義で失敗して捨てられる）。
/// - **失敗の記録**: 評価の失敗を用途ラベル付きでログに残す（TASK-548）。
///   `log stream --predicate 'subsystem == "com.degino.befold"'` で拾える。
///   JS が**返らない**（無限ループ等）場合は completion 自体が呼ばれないので、ここでは
///   検出できない。その形は scripts/webview-smoke.swift の所要時間アサートが受け持つ。
///
/// renderer はこの型を所有するため、寿命は必ず renderer が長い(unowned)。
@MainActor
public final class ViewerScriptPort {
    private static let log = Logger(subsystem: "com.degino.befold", category: "viewer-script")

    private unowned let renderer: ViewerRenderer

    init(renderer: ViewerRenderer) {
        self.renderer = renderer
    }

    /// 準備完了を待ってから、その時点の面へ評価する。結果が要るときだけ `onResult` を渡す
    /// （失敗時は呼ばない）。面が無ければ何もしない。
    public func send(_ script: String, label: String, onResult: ((Any?) -> Void)? = nil) {
        renderer.runWhenReady { [weak renderer] in
            guard let surface = renderer?.surface else { return }
            Self.evaluate(script, label: label, on: surface, onResult: onResult)
        }
    }

    /// **既に準備完了のゲートの内側にいる**呼び出し元用（描画の dispatcher、1 回描画）。
    /// 送り先の面は呼び出し側が捕まえたものを使い、保留もしない。dispatcher の
    /// 「送信とミラー確定を await 無しの一続きに」（TASK-334/336）を崩さないため同期で評価する。
    func evaluate(_ script: String, label: String, on surface: any RenderSurface) {
        Self.evaluate(script, label: label, on: surface, onResult: nil)
    }

    /// 評価の完了（返す Promise の解決）を待つ。1 回描画の完了待ちと、QuickLook の
    /// 描画中表示の取り外しが使う。準備完了のゲートの内側から呼ぶこと。
    @discardableResult
    func call(_ script: String, label: String, on surface: any RenderSurface) async -> Any? {
        do {
            return try await surface.callScript(script)
        } catch {
            Self.logFailure(label: label, error: error)
            return nil
        }
    }

    private static func evaluate(
        _ script: String, label: String, on surface: any RenderSurface, onResult: ((Any?) -> Void)?
    ) {
        surface.evaluateScript(script) { result in
            switch result {
            case let .success(value): onResult?(value)
            case let .failure(error): logFailure(label: label, error: error)
            }
        }
    }

    private static func logFailure(label: String, error: Error) {
        log.error(
            "viewer script failed (\(label, privacy: .public)): \(error.localizedDescription, privacy: .public)"
        )
    }
}
