import AppKit
import BefoldKit

// MARK: - File Navigation

/// このウィンドウが**どのファイルを提示しているか**を移す操作——ファイル切替・
/// リネーム追随・フォルダー移動・戻る/進む——を受け持つ。
///
/// 移した先の表示状態(倍率・スクロール位置・表示モード)をどう決めるかは
/// `ViewerDocumentPresenter.swift` の担当で、ここはその呼び出し順だけを持つ。
/// 一覧の選択同期と履歴の記録は `SidebarNavigator` へ委譲する。
@MainActor
extension ViewerWindowController {
    /// CLI の `--sidebar`/`--no-sidebar` から、この既存ウィンドウのサイドバー開閉を設定する。
    func setSidebarCollapsed(_ collapsed: Bool) {
        sidebarCollapsible?.setSidebarCollapsed(collapsed)
    }

    /// このウィンドウをキーウィンドウにして前面へ出す。
    func focusWindow() {
        window?.makeKeyAndOrderFront(nil)
    }

    /// サイドバーで別フォルダーへ移動する。詳細は SidebarNavigator に委譲し、移動先で
    /// フォルダー一覧を出すと決まったら意図を書く(書く口はこの窓だけが持つ。ADR 0013)。
    func navigateToFolder(_ url: URL) {
        sidebar.navigateToFolder(
            url,
            presentingFolder: { [weak self] in self?.presentationIntent.present(.folder($0)) }
        )
    }

    /// サイドバーの戻る/進む・履歴メニューから呼ばれる。offset 負=戻る / 正=進む。
    /// フォルダー一覧の履歴なら、一覧の着地を待たずにその一覧を出す。
    func navigateHistory(by offset: Int) {
        sidebar.navigateHistory(by: offset) { [weak self] in self?.presentationIntent.presentExisting($0) }
    }

    /// スライド窓の前後移動(TASK-593.3)。行き先の解決は `SlideKeyAction` が持ち、
    /// ここは通常窓と同じ `switchFile(to:)` を通すだけ(履歴・タイトル・per-file の
    /// 表示メモリが従来どおり効く)。
    func moveToAdjacentFile(_ action: SlideKeyAction) {
        let model = fileListModel
        guard let destination = action.destination(
            in: model.listSnapshot, from: model.selection
        ) else { return }
        switchFile(to: destination.url)
    }

    /// サイドバーで別ファイルが選択されたときにウィンドウの表示対象を切り替える。
    /// ファイル切替の実処理のみ担い、選択同期・履歴記録は SidebarNavigator へ委譲する。
    func switchFile(to newURL: URL) {
        let oldURL = fileURL
        // 開いている文書をもう一度開いた(フォルダー一覧の表示中にその文書の行を押した・
        // CLI や Finder から開き直した等)。読み込み直しは要らないが、本文には文書を出し、
        // サイドバーも文書へ合わせる(ADR 0013)。文書を出していたなら何もしない。
        guard newURL.normalizedPathKey != oldURL?.normalizedPathKey else {
            guard isPreviewingFolder else { return }
            presentationIntent.present(.file)
            return sidebar.syncAfterSwitch(to: newURL)
        }
        references.warm(forFileAt: newURL)
        switch performFileSwitch(to: newURL) {
        case .switched:
            sidebar.syncAfterSwitch(to: newURL)
        case .failed:
            SidebarPostSwitchSync.restoreSelection(on: sidebar)
        }
    }

    /// 窓の最初の文書の提示を始める(オープン契機)。init が生成手順の最後に 1 回だけ呼ぶ。
    /// もう 1 つの提示開始の契機であるファイル切替(`performFileSwitch`)と並べてここに置く。
    /// 文書無しの窓は最初の切替で提示を始めるので、比較基準(git 状態にも効く)だけを当てる。
    func beginInitialPresentation(at fileURL: URL?, overrides cliOverrides: CLIDisplayOverrides) {
        guard let fileURL else { return applyCLIDisplay(cliOverrides) }
        // クリック時解決(pathResolver)の git 追跡ファイル索引を先読みしておく。
        references.warm(forFileAt: fileURL)
        // 直接開いた場合も、切替と同じく保存済みのソース表示モードを復元する。CLI から
        // --source/--preview/--diff が指定された場合はそちらを優先し、保存値は書き換えない
        // (この起動限りの上書き)。上書きの適用は applyCLIDisplay に寄せる。既に開いている
        // ウィンドウを指定して開き直した経路(ViewerWindowManager.openViewer)と同じ降格規則を通すため。
        applyCLIDisplay(cliOverrides)
        if cliOverrides.mode == nil {
            documentPresenter.applyRestoredDisplayMode(for: fileURL)
        }
        // 倍率とスクロール位置の保存値を読むのはここと performFileSwitch だけ。
        // 表示モードのキーから引くため、applyDisplayMode の後に呼ぶこと。
        beginPresentingDocument(at: fileURL)
        sidebar.recordHistory()
    }

    /// switchFile と履歴適用が共有するファイル切替の実処理。
    /// 切替先ファイルの保存済みビューモードの復元、URL 更新、コンテンツ読込、
    /// ズーム適用、コールバック通知を行う。
    /// 操作中(アクティブ)のウィンドウを最優先するため、切替先が別ウィンドウで開いていても
    /// そのまま自ウィンドウを切り替える(他ウィンドウの前面化はしない)。存在しない場合のみ
    /// 状態を変更せず .failed を返し、アラートを表示する。
    @discardableResult
    func performFileSwitch(to newURL: URL) -> FileSwitchOutcome {
        guard source.fileExists(at: newURL) else {
            references.presentNotFound(url: newURL)
            return .failed
        }
        let oldURL = fileURL
        saveScrollPositionBeforeTransition()
        applyDisplayMode(documentPresenter.restoredDisplayMode(for: newURL))
        // 本文を出すのが最優先(ADR 0013)。サイドバーはこの後で追いつけばよく、
        // その途中の状態を本文の提示へ持ち込まない。
        presentationIntent.present(.file)
        applyURLToWindow(newURL)
        // fileExists を確認済みなので source.openFile が予約した非同期読み込みは必ず完了に達し、
        // その時点で onContentReloaded → refreshUIState() が発火する
        // (読み込み完了までは切替前の表示状態が残る)。ここでの明示呼び出しは不要。
        documentPresenter.openDocument(newURL)
        // 提示開始(ファイル切替)。applyDisplayMode の後に呼ぶこと。復元するスクロール位置は
        // 切替先の表示モードに紐付くキーから引くため、モードが確定している必要がある。
        beginPresentingDocument(at: newURL)
        delegate?.viewerWindow(self, didSwitchFileFrom: oldURL, to: newURL)
        return .switched
    }

    /// ファイルの rename / move をウィンドウに反映する。
    /// リネームは同一ファイルの改名であり、内容・表示倍率・ビューモードは原則保持する。
    func handleRename(from oldURL: URL, to newURL: URL) {
        guard newURL.normalizedPathKey != oldURL.normalizedPathKey else { return }
        applyURLToWindow(newURL)

        // 永続の倍率は保存値を移す。窓の生存期間だけの記憶は文書の記録を参照しているので、
        // 記録の URL を書き換えるだけで済む(TASK-947.2)。
        zoomStore.migrateZoom(from: oldURL, to: newURL)
        // 描画へは何も知らせない。描画は文書 ID で同じ文書かを判定し、ID はリネームで
        // 変わらない(リネーム後の再描画が切替扱いにならない = TASK-401 / TASK-947.3)。
        documentPresenter.documents.rename(from: oldURL, to: newURL)
        // 内容は不変なのでビューモードは維持する。ただし対応形式が変わり
        // (例: .md → .png)そのモードが成立しなくなる場合は降格する。
        // store.handleRename が予約した非同期読み込みの完了後に onContentReloaded が
        // 発火してツールバーが追従するため、ここでの明示的な
        // refreshUIState() 呼び出しは不要
        // (resetSourceMode() が走る場合は applySourceMode 内で再同期される)。
        // 降格の規則は ViewerDisplayMode.supported(for:) に 1 つだけ置く。ここで
        // 「supportsSourceMode でなければレンダリングへ戻す」と書き下すと、コード種別の
        // 差分表示まで巻き添えで落ちる(同じ判定を 2 箇所に持つと片方だけ直る)。
        // 引き継ぐのは記憶値ではなく「いま表示中のモード」。記憶を読み直すと、
        // 記憶されていないライブなモード(CLI --source/--preview のこの起動限りの
        // 上書き)がリネームで破棄される。
        applyDisplayMode(documentPresenter.supportedDisplayMode(displayMode, for: newURL))
        moveSidebarToDirectoryIfNeeded(of: newURL)
        delegate?.viewerWindow(self, didRenameFrom: oldURL, to: newURL)
    }

    /// リネーム先が別フォルダーなら、サイドバーの表示ディレクトリもそちらへ移す。
    private func moveSidebarToDirectoryIfNeeded(of newURL: URL) {
        let newDir = newURL.deletingLastPathComponent()
        if newDir.normalizedPathKey != fileListModel.currentDirectory.normalizedPathKey {
            // 表示中フォルダーの書き換えは SidebarNavigator の 1 経路へ通す(TASK-465)。
            sidebar.moveCurrentDirectory(to: newDir)
        }
        sidebar.refreshFileList()
    }

    /// ウィンドウのタイトルと representedURL を更新する。
    /// 実処理と導出規則は `ViewerWindowChrome`(器の責務)へ委譲する。
    ///
    /// - Parameter newURL: いま提示しようとしている文書。ファイル切替の途中では
    ///   `ViewerStore` の現在 URL がまだ更新されていないため、呼び出し側から渡す。
    ///   フォルダー一覧を出しているかどうかは窓の意図(`presentationIntent`)が決める。
    func applyURLToWindow(_ newURL: URL?) {
        guard let window else { return }
        ViewerWindowChrome.applyURL(
            newURL, presenting: presentationIntent.target, openedAsNewWindow: openedAsNewWindow, to: window
        )
    }
}
