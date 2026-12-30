import AppKit

/// ツールバーに置くセグメントコントロール(オン・オフのボタンとモード切替)の生成と、
/// オン・オフの見た目の描き分け、そのためのアイコンの使い回しを担う。
///
/// どのアイテムを置き、いつどの状態を反映するかは `ViewerToolbarController` が決める。
/// ここは「渡された状態をコントロールの見た目へどう載せるか」だけを持ち、窓の状態を知らない。
@MainActor
enum ToolbarSegmentControls {
    /// セグメント 1 つ分の幅。アイコンが入れ替わっても幅が動かないよう固定する。
    private static let segmentWidth: CGFloat = 32

    /// オン・オフを持つボタン。1 区画のセグメントにして、オンの見た目をモード切替セグメントの選択
    /// (グレーの地)と揃える。NSButton のオンや `.selectAny` の選択はアクセント色の塗りになり揃わないため、
    /// `.selectOne` にして選択は状態の反映(`setToggleSegment`)だけで決める(macOS 27 で実測)。
    static func makeToggleSegment(
        symbol: String, label: String, target: AnyObject, action: Selector
    ) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            images: [symbolImage(symbol, label: label)],
            trackingMode: .selectOne,
            target: target,
            action: action
        )
        control.setWidth(segmentWidth, forSegment: 0)
        return control
    }

    /// レンダリング/ソースのモード切替セグメントコントロールを生成する。
    /// セグメントの並びと個数は ModeSegments.all だけが決める。
    static func makeModeSegmentedControl(target: AnyObject, action: Selector) -> NSSegmentedControl {
        let labels = ModeSegments.all.map { String(localized: ModeSegments.labelKey(for: $0), bundle: .l10n) }
        let images = zip(ModeSegments.all, labels).map { side, label in
            symbolImage(ModeSegments.symbol(for: side), label: label)
        }
        let segmentedControl = NSSegmentedControl(
            images: images,
            trackingMode: .selectOne,
            target: target,
            action: action
        )
        // シンボルごとの固有幅に引きずられて 2 つのセグメント幅が揃わないよう、幅を明示的に固定する。
        // ツールチップは状態の反映（`applyModeToggleState`）で付ける。
        for index in labels.indices {
            segmentedControl.setWidth(segmentWidth, forSegment: index)
        }
        return segmentedControl
    }

    /// オン・オフのセグメントへ状態を反映する。1 区画のセグメントは選択中のアイコンを白で描き、
    /// 地のグレーに埋もれる(macOS 27 で実測。モード切替の選択は黒のまま)。選択中だけ文字色で塗った
    /// 画像に差し替えて、モード切替の選択と見た目を揃える。
    /// 読み上げ名はコントロールに付ける。選択中の画像は説明が空なので、画像任せだと機能名が読まれない。
    static func setToggleSegment(_ control: NSSegmentedControl, symbol: String, label: String, isOn: Bool) {
        control.setSelected(isOn, forSegment: 0)
        control.setAccessibilityLabel(label)
        control.setImage(isOn ? selectedSymbolImage(symbol) : symbolImage(symbol, label: label), forSegment: 0)
    }

    /// 選択中のオン・オフセグメントのアイコン。文字色(外観に追従する動的色)で塗る。
    private static func selectedSymbolImage(_ symbol: String) -> NSImage {
        let key = symbol + "#selected"
        if let cached = symbolImages[key] { return cached }
        let image = symbolImage(symbol, label: "")
            .withSymbolConfiguration(.init(paletteColors: [.labelColor]))!
        symbolImages[key] = image
        return image
    }

    /// セグメントのアイコン。`ViewerToolbarController.refreshToolbarState` は再読込のたびに走るため、
    /// シンボル名ごとに 1 枚だけ作って使い回す。
    private static var symbolImages: [String: NSImage] = [:]

    /// シンボル名ごとに 1 枚だけ作って使い回すため、同じシンボルからは常に同一インスタンスが
    /// 返る。テストはこの同一性でアイテムへの反映を確かめる。
    /// 共有物なので説明は作成時の `label` のまま書き換えない(窓ごとに違う状態を載せると、
    /// 別の窓の状態が読み上げられる)。状態で変わる説明はボタン側へ付ける。
    static func symbolImage(_ symbol: String, label: String) -> NSImage {
        if let cached = symbolImages[symbol] { return cached }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)!
        symbolImages[symbol] = image
        return image
    }
}
