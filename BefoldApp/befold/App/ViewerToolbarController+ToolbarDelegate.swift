import AppKit

/// NSToolbarDelegate 準拠と、宣言(ToolbarItemSpec)からのアイテム・ビュー生成。
extension ViewerToolbarController {
    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let spec = Self.layout.first(where: { $0.identifier == itemIdentifier })?.spec else { return nil }
        return makeItem(for: spec)
    }

    /// 宣言(ToolbarItemSpec)からツールバーアイテムを組み立て、生成時点の状態を初期反映する。
    private func makeItem(for spec: ToolbarItemSpec) -> NSToolbarItem {
        let label = String(localized: spec.labelKey, bundle: .l10n)
        let item = NSToolbarItem(itemIdentifier: spec.identifier)
        item.label = label
        item.view = makeView(for: spec.view, label: label)
        item.isNavigational = spec.isNavigational
        // ウィンドウが狭まりオーバーフロー(») メニューに収容される際、view ベースの
        // アイテムは menuFormRepresentation が無いと action の無い死んだ項目になるため設定する。
        if let menuAction = spec.menuAction {
            let menuItem = NSMenuItem(title: label, action: menuAction, keyEquivalent: "")
            menuItem.target = self
            item.menuFormRepresentation = menuItem
        }
        // 生成直後のアイテムはまだ toolbar.items に含まれないため、
        // refreshToolbarState() では拾えない。ここで直接反映する。
        if host == nil {
            item.autovalidates = false
            item.isEnabled = false
            (item.view as? NSControl)?.isEnabled = false
            item.menuFormRepresentation?.isEnabled = false
        } else {
            spec.applyState(self, item)
        }
        return item
    }

    /// 宣言された view の種類に対応するビューを生成する。
    /// - Parameter label: アイテムのラベル。ボタンのアクセシビリティ記述に使う。
    private func makeView(for kind: ToolbarItemSpec.ViewKind, label: String) -> NSView {
        switch kind {
        case let .toggleButton(symbol, action):
            return makeToggleSegment(symbol: symbol, label: label, action: action)
        case let .button(symbol, action):
            let button = NSButton(
                image: NSImage(systemSymbolName: symbol, accessibilityDescription: label)!,
                target: self,
                action: action
            )
            button.bezelStyle = .texturedRounded
            return button
        case let .historyButton(symbol, offset):
            return HistoryButtonView(
                systemImage: symbol,
                accessibilityLabel: label,
                primaryOffset: offset,
                onNavigate: { [weak self] offset in self?.host?.navigateHistory(by: offset) }
            )
        case .modeSegments:
            return makeModeSegmentedControl()
        }
    }

    /// オン・オフを持つボタン。1 区画のセグメントにして、オンの見た目をモード切替セグメントの選択
    /// (グレーの地)と揃える。NSButton のオンや `.selectAny` の選択はアクセント色の塗りになり揃わないため、
    /// `.selectOne` にして選択は状態の反映(`setToggleSegment`)だけで決める(macOS 27 で実測)。
    private func makeToggleSegment(symbol: String, label: String, action: Selector) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            images: [Self.symbolImage(symbol, label: label)],
            trackingMode: .selectOne,
            target: self,
            action: action
        )
        control.setWidth(Self.segmentWidth, forSegment: 0)
        return control
    }

    /// レンダリング/ソースのモード切替セグメントコントロールを生成する。
    /// セグメントの並びと個数は ModeSegments.all だけが決める。
    private func makeModeSegmentedControl() -> NSSegmentedControl {
        let labels = ModeSegments.all.map { String(localized: ModeSegments.labelKey(for: $0), bundle: .l10n) }
        let images = zip(ModeSegments.all, labels).map { side, label in
            Self.symbolImage(ModeSegments.symbol(for: side), label: label)
        }
        let segmentedControl = NSSegmentedControl(
            images: images,
            trackingMode: .selectOne,
            target: self,
            action: #selector(modeSegmentChanged(_:))
        )
        // シンボルごとの固有幅に引きずられて 2 つのセグメント幅が揃わないよう、幅を明示的に固定する。
        for (index, label) in labels.enumerated() {
            segmentedControl.setWidth(Self.segmentWidth, forSegment: index)
            segmentedControl.setToolTip(label, forSegment: index)
        }
        return segmentedControl
    }

    /// セグメント 1 つ分の幅。アイコンが入れ替わっても幅が動かないよう固定する。
    private static let segmentWidth: CGFloat = 32

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.layout.map(\.identifier).filter { hasSidebar || $0 != .sidebarTrackingSeparator }
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.layout.map(\.identifier) + [.space]
    }
}
