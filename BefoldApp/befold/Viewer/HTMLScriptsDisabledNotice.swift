import SwiftUI

/// 直接表示した HTML のスクリプトを実行していないことを、面の下で伝える 1 行(TASK-957)。
///
/// 面に重ねず下に並べる。重ねると、文書の末尾や画面下に固定された要素を隠すため。
/// 出すかどうかは `ViewerContentState.showsScriptsDisabledNotice(isSourceMode:)` が決める。
struct HTMLScriptsDisabledNotice: View {
    var body: some View {
        Label(
            String(localized: "viewer.html.scriptsDisabled", bundle: .l10n),
            systemImage: "info.circle"
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Divider() }
    }
}
