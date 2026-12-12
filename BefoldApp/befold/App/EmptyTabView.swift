import AppKit
import SwiftUI

/// 空タブの画面。文書もフォルダー一覧も出していない窓の本文(`PreviewTarget.empty`)。
struct EmptyTabView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(String(localized: "tab.empty.title", bundle: .l10n))
                .font(.title2)
            Text(String(localized: "tab.empty.detail", bundle: .l10n))
                .foregroundStyle(.secondary)
            Button(String(localized: "menu.file.open", bundle: .l10n)) {
                NSApp.sendAction(#selector(AppDelegate.showOpenPanel), to: nil, from: nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
