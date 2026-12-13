@testable import befold
import BefoldKit

/// テストが台帳を文書の有無で分けて見るための絞り込み。本番の台帳は窓の配列 1 本で、
/// 文書の窓と文書の無い窓を分けて持たない(TASK-947.1)。
@MainActor
extension ViewerWindowManager {
    /// 文書を出している窓の、正規化したパスの集合(同じファイルの重複窓は 1 つに数える)。
    var documentPaths: Set<String> {
        Set(controllers.compactMap { $0.fileURL?.normalizedPathKey })
    }

    /// まだ文書を開いていない窓(⌘T の空タブ・フォルダーの一覧の窓)。
    var documentlessControllers: [ViewerWindowController] {
        controllers.filter { $0.fileURL == nil }
    }
}
