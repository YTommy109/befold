import AppKit

/// 戻る/進むのツールバーボタン。クリックで primary 移動(戻る/進む 1 段)、
/// 長押し・右クリック・Cmd+クリックで履歴メニューをポップアップする。
/// ツールバーの中では、Ctrl+クリックではツールバー自身のメニューが出る(実機で確認)。
final class HistoryButtonView: NSButton {
    /// 履歴の向き(-1=戻る / +1=進む)。メニュー項目のオフセットの符号に使う。
    private var primaryOffset = -1
    /// 履歴メニューに表示するエントリ(現在位置に近い順)。
    private var entries: [HistoryEntry] = []
    /// クリックで 1 段移動する。履歴メニューの選択(`onNavigate`)とは分ける。
    private var onClick: (() -> Void)?
    /// 履歴メニューで選んだ項目へ移動する。
    private var onNavigate: ((Int) -> Void)?

    convenience init(
        systemImage: String,
        accessibilityLabel: String,
        primaryOffset: Int,
        onClick: @escaping () -> Void,
        onNavigate: @escaping (Int) -> Void
    ) {
        self.init(frame: .zero)
        self.primaryOffset = primaryOffset
        self.onClick = onClick
        self.onNavigate = onNavigate
        bezelStyle = .texturedRounded
        imagePosition = .imageOnly
        setButtonType(.momentaryPushIn)
        image = NSImage(
            systemSymbolName: systemImage,
            accessibilityDescription: accessibilityLabel
        )
        isEnabled = false
        // VoiceOver やキーボードで押したときは mouseDown を通らず、AppKit がこの action を送る。
        target = self
        action = #selector(primaryClicked(_:))
    }

    /// クリックもマウス以外の押し方も、ここだけを通る。
    @objc private func primaryClicked(_ sender: Any?) {
        onClick?()
    }

    /// 履歴状態の変化をボタンへ反映する。
    func updateState(isEnabled: Bool, entries: [HistoryEntry]) {
        self.isEnabled = isEnabled
        self.entries = entries
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }

        // NSButton では Ctrl+click が rightMouseDown へ転送されない場合がある
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) {
            showMenu()
            return
        }

        highlight(true)
        let deadline = Date(timeIntervalSinceNow: 0.3)
        var clickedInside = false
        var mouseUp = false
        while let next = window?.nextEvent(
            matching: [.leftMouseUp, .leftMouseDragged],
            until: deadline,
            inMode: .eventTracking,
            dequeue: true
        ) {
            if next.type == .leftMouseUp {
                mouseUp = true
                let location = convert(next.locationInWindow, from: nil)
                clickedInside = bounds.contains(location)
                break
            }
        }
        highlight(false)

        if clickedInside {
            sendAction(action, to: target)
        } else if !mouseUp {
            showMenu()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        showMenu()
    }

    private func showMenu() {
        guard !entries.isEmpty else { return }
        let menu = NSMenu()
        let direction = primaryOffset < 0 ? -1 : 1
        for (index, entry) in entries.enumerated() {
            let (title, icon) = Self.menuLabel(for: entry)
            menu.addActionItem(
                title: title, action: #selector(menuItemClicked(_:)), target: self,
                image: icon, tag: direction * (index + 1)
            )
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height + 2), in: self)
    }

    /// ラベルは **そのエントリが提示していた対象**(`HistoryPresentation`)から作る。
    /// 開いている文書(`HistoryEntry.file`)から作ってはならない。フォルダー一覧を出していた
    /// エントリでも文書は開いたままなので、直前に見ていたファイル名が並ぶ(TASK-468)。
    /// アイコンはタイトルと同じ対象から作るので、生成は共通のまま 1 度だけ書く。
    private static func menuLabel(for entry: HistoryEntry) -> (String, NSImage) {
        switch entry.presentation {
        case .file:
            // `.file` は文書を開いていたときだけ記録されるので、選択(= 文書)は必ずある。
            let url = entry.selectionURL ?? entry.directory
            let title = "\(url.lastPathComponent) — \(entry.directory.lastPathComponent)"
            return (title, NSMenuItem.icon(forFile: url.path))
        case let .folder(selection):
            let target = selection ?? entry.directory
            return (target.lastPathComponent, NSMenuItem.icon(forFile: target.path))
        }
    }

    /// 履歴メニューの選択。テストから呼べるよう internal にしてある。
    @objc func menuItemClicked(_ sender: NSMenuItem) {
        onNavigate?(sender.tag)
    }
}
