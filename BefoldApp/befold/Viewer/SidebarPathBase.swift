import BefoldKit
import Foundation

/// 相対パスコピー・Quick Open の基準になるディレクトリ(窓ごと)。
///
/// `FileListModel` から分けてあるのは、ここが一覧・選択・git 状態のどれとも結び付かず、
/// 「パスを何に対して相対化するか」と、その基準から決まる git 機能の可否だけを持つから
/// (TASK-953)。
@MainActor
@Observable
final class SidebarPathBase {
    /// このウィンドウでこれまでにアクティブになった最上位のディレクトリ。
    /// パスコピー機能の相対パス基準として使う(SidebarNavigator.navigateToFolder が更新)。
    var rootDirectory: URL

    /// 相対パスコピー・Quick Open の基準ディレクトリ。ヘッダーのインジケータ表示に使う。
    /// git ルートの解決はリポジトリを開くディスク I/O を伴うため View の body では行わず、
    /// SidebarNavigator が一覧更新と同じ契機でメイン外から解決して書き込む。
    /// 解決前(初回表示直後)は nil でインジケータを出さない。
    var baseDirectory: BaseDirectoryDescriptor?

    /// 「変更のあるファイルのみ」を出してよいか。**メニューもヘッダーもこの値だけを見る。**
    ///
    /// 絞り込む git 状態が無いフォルダーでは、押せても何も起きない(TASK-537)。判定の実体は
    /// `BaseDirectoryDescriptor.allowsGitFeatures(_:)` にあり、差分表示側
    /// (`GitDiffAvailability`)も同じものを見るので、両者の条件がずれない。
    var canFilterChangedFiles: Bool {
        BaseDirectoryDescriptor.allowsGitFeatures(baseDirectory)
    }

    init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory
    }

    /// 「相対パスをコピー」で書き込む文字列。**規則の実装はここ 1 箇所だけ**にする
    /// (サイドバーと本文のパス参照メニューが同じ項目を持つため。TASK-422)。
    func relativePathForCopy(_ url: URL) -> String {
        PathRelativizer.relativePath(of: url, relativeTo: baseDirectory?.url ?? rootDirectory)
    }
}
