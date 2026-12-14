import BefoldKit
import Foundation

/// 履歴エントリを記録した時点で **サイドバーが提示していた対象**。
///
/// 「開いている文書(`HistoryEntry.file`)」とは別物であることが要点。フォルダー行を
/// 選んで一覧を出している間も文書は開いたままなので、2 つは同時に別の URL を指す。
/// 復元時にどちらを提示すべきかは文書側からは決まらない。
///
/// 持つのは生の選択 URL ではなく **記録時の窓の意図(`PresentationIntent`)から起こした
/// 事実**。「選択が file と違えばフォルダーだったのだろう」という推論に頼ると、提示種別を
/// 知りたい読み手(履歴メニューのラベル)が選択の中身を解釈し直すことになる(TASK-468)。
enum HistoryPresentation {
    /// ファイルを提示していた。文書はエントリの `file` が指す(サイドバーの選択からは作らない /
    /// TASK-930.5)。URL を持たないのは、`file` と同じ値を 2 か所に置くとリネームで片方が古くなるため。
    case file
    /// フォルダー一覧を提示していた。URL は選択していたフォルダー行。
    /// 選択を消して現在ディレクトリ自身の一覧を出していたときは nil。
    case folder(URL?)
}

/// 記録時にサイドバーが表示していたディレクトリ。
///
/// 開いていた文書の親なら、URL ではなく「文書の親」として持つ。文書を別フォルダーへ移動したとき、
/// 履歴の表示ディレクトリが文書に付いていくようにするため(移行の処理を持たない / TASK-947.2)。
enum HistoryDirectory {
    case parentOf(DocumentRecord)
    case fixed(URL)
}

/// 戻る/進む履歴の 1 エントリ。表示ディレクトリ・表示ファイル・提示対象のスナップショット。
///
/// 文書はパスではなく窓の文書の記録(`DocumentRecord`)で指す。リネーム・移動は記録の URL が
/// 変わるだけで、エントリを書き換えない(TASK-947.2)。
struct HistoryEntry: Equatable {
    /// 記録時に開いていた文書。文書を持たない窓(空タブ・フォルダー窓)では nil。
    let file: DocumentRecord?
    private let directoryRef: HistoryDirectory
    /// 記録時にサイドバーが提示していた対象。**既定値を持たせないこと。**
    /// 渡し忘れがコンパイルエラーにならないと、提示対象を落としたエントリが静かに
    /// 積まれ、復元がまたファイル前提へ戻る(TASK-468 で直したのがその状態)。
    let presentation: HistoryPresentation

    /// 表示ディレクトリが開いている文書の親なら「文書の親」として持つ。
    init(directory: URL, file: DocumentRecord?, presentation: HistoryPresentation) {
        self.file = file
        self.presentation = presentation
        let parentKey = file?.url.deletingLastPathComponent().normalizedPathKey
        if let file, parentKey == directory.normalizedPathKey {
            directoryRef = .parentOf(file)
        } else {
            directoryRef = .fixed(directory)
        }
    }

    /// 記録時にサイドバーが表示していたディレクトリ。文書の親として記録したものは、文書の今の親。
    var directory: URL {
        switch directoryRef {
        case let .parentOf(document): document.url.deletingLastPathComponent()
        case let .fixed(url): url
        }
    }

    /// 復元時に選択へ書き戻す URL。**復元はこの値をそのまま書くだけ**で、
    /// 「開いているファイルの親を探す」等のヒューリスティックを挟まない。
    var selectionURL: URL? {
        switch presentation {
        case .file: file?.url
        case let .folder(url): url
        }
    }

    /// 提示対象も等価判定に含める。含めないと「同じディレクトリで同じ文書を開いたまま
    /// フォルダー一覧へ切り替えた」エントリが重複とみなされて捨てられ、履歴に
    /// フォルダー提示が残らない。比較は今の URL で行う(記録の同一性では比べない)。
    static func == (lhs: HistoryEntry, rhs: HistoryEntry) -> Bool {
        lhs.directory.normalizedPathKey == rhs.directory.normalizedPathKey
            && lhs.file?.key == rhs.file?.key
            && lhs.isSamePresentation(as: rhs)
    }

    /// 提示種別と選択の正規化キーが一致するか。種別が違えば選択が同じでも別のエントリ
    /// (同じフォルダーを「開いた」と「一覧で選んだ」)。
    private func isSamePresentation(as other: HistoryEntry) -> Bool {
        switch (presentation, other.presentation) {
        case (.file, .file), (.folder, .folder):
            selectionURL?.normalizedPathKey == other.selectionURL?.normalizedPathKey
        default:
            false
        }
    }
}

/// タブ 1 つ分の戻る/進むナビゲーション履歴。統合 1 本のスタックとして
/// ディレクトリ移動とファイル参照を時系列で保持する。永続化はしない。
@MainActor
final class NavigationHistory {
    private(set) var entries: [HistoryEntry] = []
    /// 現在地。空のときは -1。
    private(set) var currentIndex: Int = -1

    var canGoBack: Bool {
        currentIndex > 0
    }

    var canGoForward: Bool {
        currentIndex >= 0 && currentIndex < entries.count - 1
    }

    /// 現在エントリと同一なら何もしない（重複防止）。
    /// そうでなければ「進む」履歴を破棄して末尾に追加し、現在地を末尾へ進める。
    func push(_ entry: HistoryEntry) {
        if currentIndex >= 0, entries[currentIndex] == entry { return }
        if currentIndex < entries.count - 1 {
            entries.removeSubrange((currentIndex + 1)...)
        }
        entries.append(entry)
        currentIndex = entries.count - 1
    }

    /// 現在地を offset だけ移動して移動先エントリを返す。範囲外なら nil（現在地不変）。
    ///
    /// 移動先が今のエントリと同じなら、同じ向きにもう 1 つ進める。エントリは文書を記録で指すので、
    /// ファイルを移動すると隣り合うエントリが同じ表示になることがある(sub で見た後に親フォルダーへ
    /// 移したなど)。リネームのときに履歴を書き換えない代わりに、ここで何も起きない段を飛ばす
    /// (TASK-947.2)。
    func move(by offset: Int) -> HistoryEntry? {
        guard offset != 0, entries.indices.contains(currentIndex + offset) else { return nil }
        let step = offset > 0 ? 1 : -1
        var target = currentIndex + offset
        while entries.indices.contains(target + step), currentIndex >= 0, entries[target] == entries[currentIndex] {
            target += step
        }
        currentIndex = target
        return entries[target]
    }

    /// 戻るメニュー用。現在地の 1 つ前から先頭に向かって新しい順。
    func backEntries() -> [HistoryEntry] {
        guard currentIndex > 0 else { return [] }
        return (0 ..< currentIndex).reversed().map { entries[$0] }
    }

    /// 進むメニュー用。現在地の 1 つ後から末尾に向かって近い順。
    func forwardEntries() -> [HistoryEntry] {
        guard currentIndex >= 0, currentIndex < entries.count - 1 else { return [] }
        return ((currentIndex + 1) ..< entries.count).map { entries[$0] }
    }
}
