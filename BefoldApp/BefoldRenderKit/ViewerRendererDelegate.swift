import BefoldKit
import Foundation

/// ViewerRenderer が JS 側の出来事を通知する先。アプリ本体では ViewerWindowController が実装する。
///
/// 全メソッドに「何もしない」既定実装があるため、QuickLook 拡張のような
/// 静的 1 回描画ホストは必要なものだけを実装すればよい(delegate 自体を設定しなくてもよい)。
@MainActor
public protocol ViewerRendererDelegate: AnyObject {
    /// JS 側で表示倍率が変わった。
    ///
    /// `documentID` は **その倍率が属する文書**の ID(render の表示オプションで渡した値)。
    /// JS が倍率を読むのと同じターンで payload に載せた値で、配達の遅延と無関係に実 DOM の
    /// 文書と一致する。倍率はファイル単位で永続化されるため、受け取り側は現在表示中の文書
    /// ではなく必ずこの ID から保存先を引くこと(現在値を参照すると、切替直後に届いた旧文書の
    /// 通知が切替先の倍率を上書きする = TASK-391)。描画前など、文書が定まらない場合は nil。
    /// ID はリネームで変わらないので、リネームの前後で JS へ知らせ直すものは無い(TASK-947.3)。
    ///
    /// 既定実装を置かない。名前を変えたときに古い実装が黙って既定の何もしない実装へ
    /// 置き換わる形を作らないため。
    func renderer(_ renderer: ViewerRenderer, didChangeZoom zoom: Double, forDocument documentID: Int?)
    /// リンクまたはパス参照がアクティベートされた。
    func renderer(_ renderer: ViewerRenderer, didActivateReference href: String, disposition: OpenDisposition)
    /// リンクまたはパス参照の上で ctrl+クリック(右クリック)された。
    func renderer(_ renderer: ViewerRenderer, didRequestContextMenuFor href: String)
    /// JS が検出したパス参照群の解決を要求した。
    /// 戻り値: 書かれたパス -> 解決済み絶対パス(実在するもののみ)。
    /// 解決は追跡ファイル索引の構築(libgit2 での index 列挙)やファイルの実在確認を伴いうるため非同期。実装は MainActor をブロックせずに返すこと。
    func renderer(_ renderer: ViewerRenderer, resolveReferences paths: [String]) async -> [String: String]
    /// JS 側「続きを読み込む」が押された。次チャンクと更新後の表示状態を返す。
    func rendererDidRequestMoreLines(_ renderer: ViewerRenderer) async -> LoadMoreLinesResult?
    /// 表示中の文書を読み直す。viewer.html ではなくホストが持つファイルを対象にする。
    func rendererDidRequestReload(_ renderer: ViewerRenderer)
}

public extension ViewerRendererDelegate {
    func rendererDidRequestReload(_: ViewerRenderer) {}
    func renderer(_: ViewerRenderer, didActivateReference _: String, disposition _: OpenDisposition) {}
    func renderer(_: ViewerRenderer, didRequestContextMenuFor _: String) {}
    func renderer(_: ViewerRenderer, resolveReferences _: [String]) async -> [String: String] {
        [:]
    }

    func rendererDidRequestMoreLines(_: ViewerRenderer) async -> LoadMoreLinesResult? {
        nil
    }
}
