import BefoldKit
import Foundation

/// 対象ファイルの監視まわり。開く／監視を張り替える／rename を追従する／
/// 削除を（グレース期間つきで）確定する、という「どのファイルを見ているか」の管理を担う。
/// 読み込みそのものは `DocumentSource+Loading` の loadContent へ委ねる。
@MainActor
extension DocumentSource {
    /// 指定 URL のファイルを開き、ファイル監視を開始する。
    /// 既に別のファイルを開いている場合は、先に監視を停止してから切り替える。
    /// documentID は窓内の文書 ID(`DocumentRecord.documentID`)。描画はこれで同じ文書かを判定する。
    /// 呼んでよいのは `ViewerDocumentPresenter.openDocument` だけ(前のファイルの差分を捨てる
    /// 提示側の処理と対にするため)。
    func openFile(_ url: URL, documentID: Int) {
        fileGoneWatchdog.cancel()
        fileWatcher?.stop()
        setRequest(url, documentID: documentID)
        loadContent()

        fileWatcher = makeWatcher(url, watcherDebounceDelay, { [weak self] in
            self?.loadContent()
        }, { [weak self] newURL in
            self?.handleRename(to: newURL)
        })
    }

    /// 注入された fileReader を通したファイル存在確認(ディレクトリを含む)。
    /// ウィンドウ層(ViewerWindowController)の switch/rename/リンク遷移の存在ガードが
    /// 静的な DefaultFileReader を直接叩かず、読み込みと同一の fileReader を共有できるようにする
    /// (テストで InMemoryFileReader を注入した source 経由でモック化するため)。
    func fileExists(at url: URL) -> Bool {
        fileReader.fileExists(at: url)
    }

    /// 監視対象ファイルの rename / move を反映する。
    /// コンテンツの再読込を予約したうえでウィンドウ側へ通知する。着地した filePath / fileType は
    /// apply() で content と同時にのみ更新する(requestedURL / requestedFileType 参照)。
    private func handleRename(to newURL: URL) {
        let oldURL = requestedURL
        // 同じ文書のままなので文書 ID は保つ(描画がリネームを切替と取り違えない)。
        setRequest(newURL, documentID: requestedDocumentID)
        loadContent()
        if let oldURL {
            onFileRenamed?(oldURL, newURL)
        }
    }

    /// グレース期間後にファイルの不在を再確認し、確定したら onFileGone を発火する。
    /// 待機と張り替えは `FileGoneWatchdog` が持つ。ここは「何をもって消えたとするか」だけを渡す。
    func scheduleFileGone() {
        fileGoneWatchdog.schedule { [weak self] in
            guard let self, let filePath = contentState.filePath else { return }
            guard !fileReader.fileExists(at: filePath.resolvingSymlinksInPath()) else { return }
            onFileGone?()
        }
    }
}
