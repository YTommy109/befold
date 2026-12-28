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
            ToolbarSegmentControls.makeToggleSegment(symbol: symbol, label: label, target: self, action: action)
        case let .historyButton(symbol, offset):
            HistoryButtonView(
                systemImage: symbol,
                accessibilityLabel: label,
                primaryOffset: offset,
                onClick: { [weak self] in self?.historyButtonClicked(by: offset) },
                onNavigate: { [weak self] offset in self?.host?.navigateHistory(by: offset) }
            )
        case .modeSegments:
            ToolbarSegmentControls.makeModeSegmentedControl(target: self, action: #selector(modeSegmentChanged(_:)))
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.layout.map(\.identifier).filter { hasSidebar || $0 != .sidebarTrackingSeparator }
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.layout.map(\.identifier) + [.space]
    }
}
