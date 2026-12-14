import AppKit
import BefoldKit

/// 本文中のリンク・パス参照を「開く / 見つからないと伝える / 右クリックメニューを出す」層。
/// 窓ごとに 1 個で、`ViewerWindowController` が持つ(TASK-953 で窓の拡張から切り出した)。
///
/// 解決そのもの(索引の先読み・相対パスの解決・外部 URL の判別)は
/// `ReferenceResolutionCoordinator` が持ち、ここはその結果を窓の操作へ繋ぐ。
///
/// 右クリックメニューは `ReferenceMenuPresenter` が丸ごと担う(項目定義・表示・実行が
/// 1 つの流れなので、離すと `#selector` の対応が読めなくなる)。ここはその呼び出しだけ。
///
/// 窓への操作(ファイル切替・別タブ/別ウィンドウで開く・相対パスの算出)は
/// `ViewerReferenceRouterHost` 越しに行う。窓が先に解放されたら何もしない。
@MainActor
final class ViewerReferenceRouter {
    /// 参照を開く先の窓。循環参照を避けるため weak。
    weak var host: (any ViewerReferenceRouterHost)?
    /// 外部 URL(http/https)をブラウザで開く処理。本番では NSWorkspace 経由。
    /// テストが実ブラウザを起動せずに済むよう注入可能にしている。
    /// 渡す先は `menu` と `actions.openExternal` の 2 箇所だけ。
    private let externalOpener: (URL) -> Void
    /// 参照の解決に使う読み取り口(窓の `DocumentSource` と共有する)。
    private let fileReader: any FileReading
    /// git 追跡ファイルの索引。本番では全ウィンドウで 1 個を共有する。
    private let gitIndex: any GitFileIndexing

    /// パス参照の解決(索引の先読み・クリック時のオープン・表示時の一括解決)を担う。
    /// fileReader は窓の source と共有する(既存の fileExists 共有と同じ理由で
    /// InMemoryFileReader 注入テストと整合させる)。
    /// 外からは触らせず、窓が要る操作だけをこの型のメソッドとして出す。
    private lazy var coordinator = ReferenceResolutionCoordinator(
        baseURL: { [weak self] in self?.host?.fileURL }, actions: actions,
        fileReader: fileReader, gitIndex: gitIndex
    )
    /// 参照の右クリックメニュー(項目定義・表示・実行)。`@objc` アクションを含めて向こう側に閉じる。
    private(set) lazy var menu = ReferenceMenuPresenter(
        relativePathForCopy: { [weak self] url in self?.host?.relativePathForCopy(url) },
        openReference: { [weak self] url, disposition in self?.open(url, disposition: disposition) },
        externalOpener: externalOpener
    )

    init(externalOpener: @escaping (URL) -> Void, fileReader: any FileReading, gitIndex: any GitFileIndexing) {
        self.externalOpener = externalOpener
        self.fileReader = fileReader
        self.gitIndex = gitIndex
    }

    /// 解決結果の届け先。生成は coordinator / menu の 1 箇所ずつだけ。
    /// 循環参照を避けるため、いずれの処理も self を弱参照で捕捉する。
    var actions: ReferenceActions {
        ReferenceActions(
            open: { [weak self] url, disposition in self?.open(url, disposition: disposition) },
            openExternal: { [weak self] url in self?.externalOpener(url) },
            presentNotFound: { [weak self] url in self?.presentNotFound(url: url) },
            presentContextMenu: { [weak self] url, isExternal in
                self?.presentContextMenu(for: url, isExternal: isExternal)
            }
        )
    }

    /// リンク/パス参照のアクティベーションを処理する。
    /// テスト(@testable import)から回帰テストとして直接呼べるよう internal にする(外部公開はしない)。
    func handleOpenReference(href: String, disposition: OpenDisposition) {
        coordinator.handleOpenReference(href: href, disposition: disposition)
    }

    /// 参照の ctrl+クリック(右クリック)。解決してからメニューを出す。
    func handleContextMenu(href: String) {
        coordinator.handleContextMenu(href: href)
    }

    /// クリック時解決の git 追跡ファイル索引を、`url` を開く前に先読みしておく。
    func warm(forFileAt url: URL) {
        coordinator.warm(forFileAt: url)
    }

    /// 走行中の参照オープン。**テスト専用の読み取り口**で、完了を待つために使う。
    var pendingOpenReferenceTask: Task<Void, Never>? {
        coordinator.pendingOpenReferenceTask
    }

    /// 解決器の差し替え口。**テスト専用**(実ファイルや git を使わずに解決結果を決めるため)。
    var resolver: TrackedPathResolver {
        get { coordinator.resolver }
        set { coordinator.resolver = newValue }
    }

    /// パス参照群を解決し、実在するものだけ「書かれたパス→解決済み絶対パス」で返す(表示時解決用)。
    func resolveReferences(_ paths: [String]) async -> [String: String] {
        await coordinator.resolveReferences(paths)
    }

    /// 解決できたパス参照を、開き方(disposition)に応じてこの窓/別タブ/別ウィンドウで開く。
    func open(_ url: URL, disposition: OpenDisposition) {
        guard let host else { return }
        switch disposition {
        case .currentTab:
            host.switchFile(to: url)
        // `.slide` はリンク由来では起こらない(`OpenDisposition` の doc)が、`default` では
        // なく明示して列挙する——case を足したときにここが黙って素通りしないため。
        case .newTab, .newWindow, .slide:
            host.openFileElsewhere(url, disposition, .afterSource, host.window) // 文書からの派生タブは親の直後へ(TASK-611)
        }
    }

    /// 参照先が見つからないことをユーザーに知らせる。
    /// window があればシート、無ければモーダルで表示する(判定は FileNotFoundUI 側)。
    func presentNotFound(url: URL) {
        FileNotFoundUI.present(url: url, over: host?.window)
    }

    /// リンク/パス参照の ctrl+クリック(右クリック)でコンテキストメニューを表示する。
    /// 項目定義・表示・実行は ReferenceMenuPresenter に閉じている(`@objc` アクションも向こう側)。
    func presentContextMenu(for url: URL, isExternal: Bool) {
        menu.present(for: url, isExternal: isExternal, in: host?.window)
    }
}

/// `ViewerReferenceRouter` が参照を開く先。`ViewerWindowController` が準拠する。
@MainActor
protocol ViewerReferenceRouterHost: AnyObject {
    /// シート・メニューの表示先であり、別タブを並べる基準の窓。
    var window: NSWindow? { get }
    /// 参照解決の基準になる、いま表示中のファイル。
    var fileURL: URL? { get }
    /// 「相対パスをコピー」の算出(サイドバーの同名項目と同じ規則を使う / TASK-422)。
    func relativePathForCopy(_ url: URL) -> String?
    /// 別のタブ/ウィンドウで開く口。
    var openFileElsewhere: (URL, OpenDisposition, NewTabPlacement, NSWindow?) -> Void { get }
    /// この窓の中で表示対象を切り替える。
    func switchFile(to newURL: URL)
}

extension ViewerWindowController: ViewerReferenceRouterHost {
    func relativePathForCopy(_ url: URL) -> String? {
        fileListModel.pathBase.relativePathForCopy(url)
    }
}
