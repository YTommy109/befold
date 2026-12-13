import BefoldKit
import Foundation

/// 窓がこれまでに提示した文書 1 つ分の、**窓の生存期間だけ**の記録。
///
/// 表示の記憶(`WindowPresentationMemory`)・戻る/進む履歴(`HistoryEntry.file`)・⌘U の戻り先が
/// この参照を共有する。文書をパスではなくこの記録で指すので、リネームでは `url` を 1 回
/// 書き換えるだけで全員が新しいパスを見る(移す処理が要らない / TASK-947.2)。
///
/// 関心は「窓の中で文書を同定すること」だけで、表示の記憶の値は `presentation` 1 つにまとめて
/// 持つ(値の意味と読み書きは `WindowPresentationMemory`)。
/// アクター隔離を付けないのは、`HistoryEntry` の等価判定(nonisolated)から `url` を読むため。
/// 作るのも触るのも窓(メインアクター)の中だけ。
final class DocumentRecord {
    /// この記録が指す文書。書けるのは `WindowDocuments.rename(from:to:)` だけ。
    fileprivate(set) var url: URL {
        didSet { key = url.normalizedPathKey }
    }

    /// 窓の中での文書 ID。リネームでは変わらない。描画へ渡し、WebView からの通知が
    /// どの文書のものかをこれで引き当てる(`WindowDocuments.record(withID:)` / TASK-947.3)。
    let documentID: Int
    /// 照合用の正規化パス。`url` が変わったときにだけ計算し直す(照合のたびに解決しない)。
    private(set) var key: String
    /// この文書の表示の記憶。読み書きするのは `WindowPresentationMemory` だけ。
    var presentation = DocumentPresentationState()

    fileprivate init(url: URL, documentID: Int) {
        self.url = url
        self.documentID = documentID
        key = url.normalizedPathKey
    }
}

/// 窓 1 つ分の文書の記録の一覧。**窓ごとに 1 個**で、`ViewerWindowController` が持つ。
///
/// 入れ物は配列で、パスを鍵にした辞書にしない。辞書にすると、リネームのたびに鍵の付け替えが
/// 要る。記録の数は窓 1 つで開いたファイルの数で、
/// 照合は記録が持つ正規化済みの `key` との比較なので、走査で足りる。
@MainActor
final class WindowDocuments {
    private var records: [DocumentRecord] = []
    /// 次に作る記録の ID。記録を一覧から外しても戻さない(外した記録の ID を別の文書へ使い回さない)。
    private var nextID = 1

    init() {}

    /// url の記録。無ければ nil(読むだけの経路はここを使い、記録を増やさない)。
    func record(for url: URL) -> DocumentRecord? {
        let key = url.normalizedPathKey
        return records.first { $0.key == key }
    }

    /// ID の記録。一覧から外れていれば nil。
    func record(withID documentID: Int) -> DocumentRecord? {
        records.first { $0.documentID == documentID }
    }

    /// url の記録。無ければ作る(書く経路と、文書を参照として持つ経路が使う)。
    func recordCreating(for url: URL) -> DocumentRecord {
        if let existing = record(for: url) { return existing }
        let created = DocumentRecord(url: url, documentID: nextID)
        nextID += 1
        records.append(created)
        return created
    }

    /// ファイルの rename / move。旧パスの記録の `url` を新パスへ書き換える。窓の寿命の記憶への
    /// 追随はこれ 1 回で済む(記録を参照している表示の記憶・履歴・⌘U の戻り先は書き換えない)。
    ///
    /// 新パスに別の記録があれば一覧から外す(上書きのリネーム)。外さないと照合が先頭の
    /// 古い記録を返す。残すのはいま提示している文書の側で、外した記録を参照している履歴の
    /// エントリは同じパスを指したまま残る。
    func rename(from oldURL: URL, to newURL: URL) {
        guard let renamed = record(for: oldURL) else { return }
        let newKey = newURL.normalizedPathKey
        records.removeAll { $0 !== renamed && $0.key == newKey }
        renamed.url = newURL
    }
}
