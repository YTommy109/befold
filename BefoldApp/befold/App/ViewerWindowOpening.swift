import Foundation

/// 窓を生成するとき、最初に何を出すか(TASK-944.1)。
///
/// 文書の有無を窓の生成時に入口が決める。文書が無い窓は、文書を一度も開いていない
/// (`DocumentSource.requestedURL` が nil の)まま、ファイル切替で初めて文書を持つ。
/// 文書 → 文書無しの遷移は無い。
enum ViewerWindowOpening: Equatable {
    /// 文書を開いて始める。
    case document(URL)
    /// 文書を持たずに空タブの画面で始める。サイドバーは `sidebarAt` を起点にし、
    /// nil ならホームを起点に畳んだ状態で始める(TASK-944 の決定)。
    case empty(sidebarAt: URL?)
    /// 「新しいウィンドウ」(⌘N)。出すものとサイドバーの起点は `.empty` と同じ。
    case emptyWindow(sidebarAt: URL?)
    /// 文書を持たずに、フォルダーの一覧を本文に出して始める。サイドバーもそのフォルダーから。
    case folder(URL)

    /// 開く文書。文書を持たずに始める窓では nil。
    var documentURL: URL? {
        guard case let .document(url) = self else { return nil }
        return url
    }

    /// 本文の意図の初期値。
    var initialTarget: PreviewTarget {
        switch self {
        case .document: .file
        case .empty, .emptyWindow: .empty
        case let .folder(url): .folder(url)
        }
    }

    /// 「新しいウィンドウ」(⌘N)で開いたか(TASK-963)。起点の無い ⌘T の窓とは出すものもタブの枚数も
    /// 同じで、後から見分ける手がかりが無いため、生成時に決めて窓が持つ。
    var isNewWindow: Bool {
        switch self {
        case .emptyWindow: true
        case .document, .empty, .folder: false
        }
    }

    /// サイドバーの起点。文書を開くならその親、フォルダーならそのフォルダー。
    /// 起点の無い空タブはホーム。
    func sidebarDirectory(home: URL) -> URL {
        switch self {
        case let .document(url): url.deletingLastPathComponent()
        case let .empty(directory), let .emptyWindow(directory): directory ?? home
        case let .folder(url): url
        }
    }
}
