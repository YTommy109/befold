import BefoldCore
import Foundation

/// 文言は BefoldKit の Localizable.xcstrings にあるため、型(BefoldCore)と分けてここに置く。
/// CLI は英語固定の cliMessage だけを使い、BefoldKit にリンクしない(TASK-955)。
public extension RejectReason {
    /// ユーザー向けの表示文言。BefoldKit のリソースバンドルから取得するため、
    /// アプリ本体だけでなく QuickLook 拡張(appex)からも利用できる。
    var localizedMessage: String {
        switch self {
        case .unsupportedFormat:
            String(localized: "viewer.unsupported.format", bundle: .befoldKitResources)
        case .fileTooLarge:
            String(localized: "viewer.unsupported.tooLarge", bundle: .befoldKitResources)
        case .binaryContent:
            String(localized: "viewer.unsupported.binary", bundle: .befoldKitResources)
        case .damagedDocument:
            String(localized: "viewer.unsupported.damaged", bundle: .befoldKitResources)
        }
    }
}
