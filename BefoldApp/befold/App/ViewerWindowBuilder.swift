import AppKit
import BefoldKit
import SwiftUI

/// 新規ウィンドウのコントローラを、初期表示状態(サイドバー開閉・ウィンドウ枠)を
/// 解決したうえで生成する。共有依存の渡し先はここ 1 箇所で、渡し忘れれば
/// コンパイルが落ちる(既定値を持たない引数として受けている)。
///
/// 持ち主は `ViewerWindowManager` で、マネージャの init の中で 1 個だけ作る。ここが持つのは
/// コントローラを 1 つ作るところまでで、台帳への登録・delegate の配線・表示はマネージャ側に残す。
/// `gitStatusStore` は生成後に差し替えられる(`ViewerWindowManagerFactory` の後差し)ので
/// 持たずに、生成のたびに host(マネージャ)から読む。
@MainActor
final class ViewerWindowBuilder {
    /// 生成のたびに読む値と、別の窓で開く口の持ち主(マネージャ)。循環参照を避けるため weak。
    weak var host: (any ViewerWindowBuilderHost)?
    /// 窓の生成経路を素通しする共有物の束(表示設定・ストア)。
    let shared: ViewerWindowDependencies
    /// 全ウィンドウで共有する差分の取得元。ここで 1 つ持つことが、GitDiffLoader の
    /// 「同じ要求が重なったら差分取得を二重に走らせない」を窓をまたいで成立させている。
    /// 窓ごとに持つと、同じファイルを 2 窓で開いた状態の 1 回の保存で
    /// libgit2 の差分取得が窓の数だけ走る(TASK-325)。
    let diffLoader: GitDiffLoader
    /// 全ウィンドウで共有する git 追跡ファイルの索引(マネージャが持つものと同じ 1 個)。
    let gitFileIndex: any GitFileIndexing
    /// 新しいウィンドウの出発点になる寸法。**アプリ全体で 1 個**(マネージャが持つものと同じ)。
    let windowFrame: WindowFrameStore
    /// 生成するコントローラへ渡す DocumentSource(読み込み・監視)の差し替え口。nil なら
    /// ViewerWindowController が従来どおり自前で生成する(本番の既定)。
    let makeSource: (() -> DocumentSource)?
    /// 生成するコントローラへ渡すコンテンツペインの差し替え口。nil なら
    /// ViewerWindowController が従来どおり実 ViewerContentView(実 WKWebView)を生成する(本番の既定)。
    let makeContentView: (() -> AnyView)?

    /// アプリ全体で 1 つの共有物を受け取る引数には既定値を付けない(`ViewerWindowManager.init` の doc)。
    init(
        shared: ViewerWindowDependencies, diffLoader: GitDiffLoader, gitFileIndex: any GitFileIndexing,
        windowFrame: WindowFrameStore, makeSource: (() -> DocumentSource)?, makeContentView: (() -> AnyView)?
    ) {
        self.shared = shared
        self.diffLoader = diffLoader
        self.gitFileIndex = gitFileIndex
        self.windowFrame = windowFrame
        self.makeSource = makeSource
        self.makeContentView = makeContentView
    }

    func makeController(
        opening: ViewerWindowOpening, options: CLIOpenOptions, forceSidebarVisible: Bool,
        kind: ViewerWindowKind, inheriting seed: SidebarInheritance.Seed
    ) -> ViewerWindowController {
        // 解決の規則は ViewerWindowOpenPolicy が持つ(純粋な判定)。ここでは記憶へ書き戻さない。
        // 書くのは利用者の開閉操作だけ(ADR 0002「窓の状態」)で、スライド窓は toggleSidebar が
        // no-op になることで構造的に届かない。
        let initialSidebarCollapsed = ViewerWindowOpenPolicy.initialSidebarCollapsed(
            kind: kind, showSidebar: options.showSidebar, forceSidebarVisible: forceSidebarVisible,
            sourceCollapsed: seed.sidebarCollapsed,
            remembered: shared.sidebarCollapseDefaults.savedValue
        )
        // 寸法はアプリ全体で 1 個。**ここで書き戻さない**——かつては解決結果をファイルへ
        // 書き戻しており、一度開いたファイルが自分の古い値に固定されていた(TASK-583)。
        // 再起動時に窓ごとの寸法を戻すのは SessionRestorer の仕事。
        let initialFrameDescriptor = windowFrame.lastUserAdjustedFrameDescriptor(for: kind)

        return ViewerWindowController(
            opening: opening,
            shared: shared,
            diffLoader: diffLoader,
            gitFileIndex: gitFileIndex,
            gitStatusStore: host?.gitStatusStore ?? Self.gitStatusStoreWithoutHost(),
            initialSidebarCollapsed: initialSidebarCollapsed,
            kind: kind,
            initialFrameDescriptor: initialFrameDescriptor,
            inheriting: seed,
            cliOverrides: CLIDisplayOverrides(options),
            source: makeSource?(),
            makeContentView: makeContentView,
            openFileElsewhere: { [weak host] in
                host?.openElsewhere($0, disposition: $1, placement: $2, relativeTo: $3)
            }
        )
    }

    /// host が居ないのはマネージャが解放された後だけで、生成を呼ぶのはマネージャ自身なので
    /// 起きない。起きたら開発中は止め、リリースでは git 状態を持たない縮退状態で作る。
    private static func gitStatusStoreWithoutHost() -> GitStatusStore {
        assertionFailure("ViewerWindowBuilder: host(ViewerWindowManager)が解放された後に窓を作ろうとした")
        return GitStatusStore()
    }
}

/// `ViewerWindowBuilder` が生成のたびに引くもの。`ViewerWindowManager` が準拠する。
@MainActor
protocol ViewerWindowBuilderHost: AnyObject {
    /// サイドバーの git 状態バッジの取得元(後から差し替えられるので、生成のたびに読む)。
    var gitStatusStore: GitStatusStore { get }
    /// サイドバー・本文からの「新しいタブ/ウィンドウで開く」の振り分け。
    func openElsewhere(
        _ url: URL, disposition: OpenDisposition, placement: NewTabPlacement, relativeTo sourceWindow: NSWindow?
    )
}

extension ViewerWindowManager: ViewerWindowBuilderHost {}
