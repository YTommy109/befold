import SwiftUI

/// 押したボタンのショートカットを、本文の下端中央に短く重ねる表示(TASK-970)。
///
/// `text` はこの View の中だけで読む。親の body で読むと、出し入れのたびに描画面まで
/// 評価し直すことになる。
struct ShortcutHintOverlay: View {
    /// 下端からの距離。PDF のページ表示、HTML の案内、「続きを読み込む」のバナーより上に置く。
    private static let bottomPadding: CGFloat = 44

    let model: ShortcutHintModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let text = model.text {
                Text(verbatim: text)
                    .font(.title3)
                    .lineLimit(1)
                    // 狭い窓でも末尾のキーを残す。
                    .truncationMode(.middle)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator, lineWidth: 0.5))
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: model.text == nil)
        .padding(.horizontal, 12)
        .padding(.bottom, Self.bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // 下の本文のクリックとスクロールを妨げない。
        .allowsHitTesting(false)
        // 押した結果の読み上げに割り込まない。キーはツールチップで既に伝えている。
        .accessibilityHidden(true)
    }
}
