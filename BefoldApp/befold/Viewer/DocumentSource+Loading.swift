import BefoldKit
import BefoldPDFProbe
import Foundation

/// 読み込み経路。requestedURL の内容をバックグラウンドで取得し、着地した結果を
/// 表示状態へ渡す（書き換え自体は `ViewerContentState` の internal な入口が行う）。
/// 段階読み込み（チャンク）の続き取得もここが担う。
@MainActor
extension DocumentSource {
    /// 次のチャンクを読み込んで content に追記し、表示状態を返す。
    /// 末尾に達している・セッションがない場合は nil を返す。
    /// 戻り値の contentRevision は追記後の世代番号(呼び出し側が描画済みキャッシュを
    /// 同期し、直後の全文 render 誤爆を防ぐために使う)。
    func loadMoreLines() async -> LoadMoreLinesResult? {
        guard contentState.isTruncated, let session = contentState.chunkSession else { return nil }
        do {
            let result = try await session.readNextChunk()
            // 読み込み待機中の再読込(セッション交代)と競合した場合は、
            // 古いセッションの結果を捨てて新しい表示を壊さない。
            guard contentState.chunkSession === session else { return nil }
            contentState.appendChunk(result.text, isAtEnd: result.isAtEnd)
            return LoadMoreLinesResult(
                chunk: result.text, isTruncated: contentState.isTruncated,
                lineCount: contentState.displayedLineCount,
                contentRevision: contentState.contentRevision,
                loadFailed: false
            )
        } catch {
            guard contentState.chunkSession === session else { return nil }
            // セッション途中のエラーではチャンクセッションを終了し、
            // 表示済みの内容を保持する。loadContent で全体を再読込すると、
            // 10MB 超のファイルで表示済みコンテンツが fileTooLarge に置き換わるため。
            contentState.markChunkLoadFailed()
            return LoadMoreLinesResult(
                chunk: "", isTruncated: contentState.isTruncated,
                lineCount: contentState.displayedLineCount,
                contentRevision: contentState.contentRevision,
                loadFailed: true
            )
        }
    }

    /// requestedURL の読み込みを予約する。I/O・デコードはバックグラウンドで行い、
    /// 完了後にメインアクターで表示状態へ一括適用する。呼び出しごとに世代番号を進め、
    /// 追い越された古い読み込みの結果は破棄する。
    /// 明示的な再読み込みでは、同じバイト列でも相対画像等を再描画する。
    func loadContent(forceRefresh: Bool = false) {
        guard let target = requestedURL else { return }
        loadGeneration += 1
        let generation = loadGeneration
        contentState.beginLoading()
        let resolved = target.resolvingSymlinksInPath()
        let fileType = requestedFileType
        loadTask = ViewerLoadStarter.start(
            ViewerLoadPipeline.Inputs(
                resolved: resolved, fileType: fileType,
                fileReader: fileReader, contentLoader: contentLoader,
                chunkedReaderFactory: makeChunkedReader,
                isPDFReadable: PDFDataProbe.isReadable
            )
        ) { [weak self] outcome in
            self?.applyLoaded(
                outcome,
                url: target,
                fileType: fileType,
                generation: generation,
                forceRefresh: forceRefresh
            )
        }
    }

    /// 読み込み結果を表示状態へ適用する。世代が追い越されていれば捨てる。
    private func applyLoaded(
        _ outcome: ViewerLoadPipeline.Outcome, url: URL, fileType: FileType, generation: Int, forceRefresh: Bool
    ) {
        // close() でキャンセルされた、または新しい読み込みに追い越された結果は捨てる。
        guard generation == loadGeneration else { return }
        apply(outcome, url: url, fileType: fileType, forceRefresh: forceRefresh)
    }

    /// 読み込み結果を表示状態(filePath / fileType / content / rejectReason / isTruncated /
    /// 行数カウンタ / chunkSession)へ一括適用する。読み込み結果の種別ごとの差分は
    /// DisplayState の組み立て(`ViewerContentState.DisplayState.init(outcome:fileType:)`)に
    /// 閉じ込め、実際の書き換えは applyDisplayState に一本化する。
    /// filePath / fileType を content と同時にここで確定させることで、旧ファイルの content に
    /// 新ファイルの filePath や fileType が組み合わさった中間状態が描画されないようにする
    /// (task: HTML 表示直後の切替で空白表示になる不具合の再発防止)。
    private func apply(_ outcome: ViewerLoadPipeline.Outcome, url: URL, fileType: FileType, forceRefresh: Bool) {
        // 世代が一致している = 読み込みの開始後に openFile もリネームも無い(どちらも世代を進める)。
        // よって requestedDocumentID は開始時の値のままで、url と同じ文書を指す。
        contentState.finishLoading(url: url, documentID: requestedDocumentID)
        // nil はファイルが消えていた場合。表示状態の話ではないのでここで扱う。
        guard let state = ViewerContentState.DisplayState(outcome: outcome, fileType: fileType) else {
            scheduleFileGone()
            return
        }
        guard contentState.applyDisplayState(state, forceRefresh: forceRefresh) else { return }
        fileGoneWatchdog.cancel()
        // rejectReason / content(表示状態)が確定した後に通知する。
        onContentReloaded?()
    }
}
