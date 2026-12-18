import Foundation

/// ファイルの静的な読み込み(存在確認・NormalizedTextCache 生成・チャンクセッション生成・全量読み込み)を
/// 行う純粋なロジック。ViewerStore の watcher・UserDefaults・onFileGone 等のオーケストレーションから
/// 独立しているため、QuickLook 拡張のような1回描画のみを必要とするホストからも再利用できる。
public enum ViewerLoadPipeline {
    /// チャンクリーダーの生成(ファイルを開いて先頭をプローブする)を行うファクトリ。
    /// バックグラウンドの読み込みタスクから呼ばれるため、アクター隔離しない。
    public typealias ChunkedReaderFactory = @Sendable (NormalizedTextCache, FileType) throws -> any ChunkedTextReading

    /// 既定のチャンクリーダー生成。GUI 本体(ViewerStore)・QuickLook 拡張(loadOneShot)・
    /// CLI(`--check`)がすべてこれを使う。ここが分岐すると「GUI では開けるのに --check が
    /// 開けないと言う」といったホスト間のドリフトになるため、生成規則は 1 箇所に置く。
    public static let defaultChunkedReaderFactory: ChunkedReaderFactory = { cache, fileType in
        StringChunkReader(cache: cache, boundary: ChunkBoundary(fileType: fileType))
    }

    /// 読み込んだ Data が PDF として開けるかの判定。
    ///
    /// **既定値を置かない。** 判定の実体は `PDFDocument(data:)` で、これは PDFKit を
    /// 要する(BefoldCore は Foundation だけで成立する層に保つ。TASK-598)。ここから
    /// 既定実装を参照できないため、デフォルト引数は方針ではなく**構造上置けない**。
    /// 結果として渡し忘れは必ずコンパイルエラーになり、ホストごとに判定が食い違う
    /// 経路が生まれない。実装は `BefoldPDFProbe.PDFDataProbe.isReadable`。
    ///
    /// バックグラウンドの読み込みタスクから呼ばれるため、アクター隔離しない。
    public typealias PDFReadabilityProbe = @Sendable (Data) -> Bool

    /// 1 回の読み込みの入力。
    ///
    /// 個別の引数で渡すと `load` の引数が増えて `function_parameter_count` に
    /// 触れるが、束ねたのは数合わせではなく、これらが「1 回の読み込みの入力」という
    /// 1 つの関心だから(befold 側にあった `LoadInputs` を、判定 probe を加えて
    /// ここへ引き上げたもの。同じ束が 2 つあると片方だけに項目が増える)。
    ///
    /// 存在確認もデータの読み出しも `fileReader` 1 つで行う。かつては読み出し用の
    /// `ContentLoader` を別に受け取っており、別々の `FileReading` を見る組み合わせが
    /// 書けてしまっていた。
    public struct Inputs: Sendable {
        public let resolved: URL
        public let fileType: FileType
        public let fileReader: any FileReading
        public let chunkedReaderFactory: ChunkedReaderFactory
        /// PDF として開けるかの判定。既定値は構造上置けない(上の typealias を参照)。
        public let isPDFReadable: PDFReadabilityProbe

        public init(
            resolved: URL,
            fileType: FileType,
            fileReader: any FileReading,
            chunkedReaderFactory: @escaping ChunkedReaderFactory,
            isPDFReadable: @escaping PDFReadabilityProbe
        ) {
            self.resolved = resolved
            self.fileType = fileType
            self.fileReader = fileReader
            self.chunkedReaderFactory = chunkedReaderFactory
            self.isPDFReadable = isPDFReadable
        }
    }

    /// 読み込みの結果。呼び出し側(ViewerStore)がメインアクターへ持ち帰って一括適用する。
    ///
    /// 見つからない・拒否・テキスト・バイナリを別の case に分ける。成功の case は拒否理由を
    /// 持てず、拒否の case は内容・hash・キャッシュを持てない。「hash は読み込みに成功した
    /// ときだけ付く」という規則はこの形で守られる(拒否理由だけが違う読み込み同士に同じ
    /// hash が付くと、同一内容スキップが拒否理由の変化を握り潰す)。
    public enum Outcome: Sendable {
        /// ファイルが存在しない(削除グレース期間を開始する)。
        case missing
        /// 表示できない。理由はバナーの文言に使う。
        case rejected(RejectReason)
        /// 行指向ファイルのチャンクセッションを開始し、先頭チャンクを読み込んだ。
        case chunked(session: any ChunkedTextReading, cache: NormalizedTextCache, firstChunk: String, isAtEnd: Bool)
        /// テキストを全量読み込んだ。`htmlTraits` は HTML のときだけ non-nil。
        case text(String, cache: NormalizedTextCache, htmlTraits: HTMLTraits?)
        /// 画像を base64 で読み込んだ。`data:` URI として JS へ渡すため。base64 化を
        /// ここ(メインアクターの外)で済ませるのは、最大 50MB の変換を受け手に載せないため。
        case image(base64: String, contentHash: Int?)
        /// PDF を**生データのまま**読み込んだ。`PDFView` が `Data` を直接受けられるため
        /// base64 化しない(ADR 0009)。
        case pdf(Data, contentHash: Int?)
    }

    /// ファイルの存在確認・NormalizedTextCache 生成・チャンクセッション生成・全量読み込みを行う。
    /// nonisolated async のため呼び出し元のアクターを離れて実行され、
    /// I/O・デコードがメインスレッドを塞がない。
    ///
    /// host: サイズ上限・hash の計算・文字コード判定の走査量を決めるホスト(`LoadHost`)。
    /// 既定値を置かない(渡し忘れたホストが黙ってアプリ扱いになるため)。
    /// embedLocalImages: markdown 内のローカル画像を MarkdownImageEmbedder のキャッシュへ
    /// ウォームアップするかどうか。render 経路(ViewerRenderer+RenderHelpers.swift)は
    /// 従来どおり render 直前に embedLocalImages を呼ぶが、ここで先に同じ (mtime, size) キーの
    /// キャッシュを温めておくことで、render 側の呼び出しをメインスレッド上のディスク読込・
    /// base64 エンコード無しのキャッシュヒットにする。ホストが画像埋め込みを無効化する場合
    /// (QuickLook 等、rendererFeatures.embedImages == false)は false を渡し、
    /// 読込権限のないファイルへ触れないようにする。ホストからは導かない(QuickLook は
    /// 描画の設定から決めるため)。
    public static func load(
        _ inputs: Inputs,
        host: LoadHost,
        embedLocalImages: Bool = true,
        imageEmbedder: MarkdownImageEmbedder = .shared
    ) async -> Outcome {
        guard inputs.fileReader.fileExists(at: inputs.resolved) else { return .missing }

        if inputs.fileType.isBinaryContent {
            return loadBinary(inputs, host: host)
        }

        // 拒否理由を binaryContent として区別するのは、ここに来るのが必ず
        // 「NUL を含み、BOM も UTF-16 のパリティも持たない」ファイルだから
        // (isBinary の判定条件)。汎用の unsupportedFormat に丸めると、
        // テキストのはずのファイルに NUL が混入した事故を追跡できない。
        if inputs.fileReader.isBinary(at: inputs.resolved) {
            return .rejected(.binaryContent)
        }

        let sizeLimit = host.sizeLimit(for: inputs.fileType.isChunkable ? .chunkedText : .wholeText)
        if let size = inputs.fileReader.fileSize(at: inputs.resolved), size > sizeLimit {
            return .rejected(.fileTooLarge)
        }

        do {
            let data = try inputs.fileReader.readData(from: inputs.resolved)

            guard inputs.fileType.isChunkable else {
                return try loadWhole(data: data, fileType: inputs.fileType, host: host)
            }
            return try await loadChunked(
                inputs, data: data, host: host,
                embedLocalImages: embedLocalImages, imageEmbedder: imageEmbedder
            )
        } catch {
            if !inputs.fileReader.fileExists(at: inputs.resolved) { return .missing }
            // 事前サイズチェックをすり抜けた場合(fileSize が nil を返した、または
            // チェック後にファイルが肥大化した TOCTOU)、NormalizedTextCache.init が
            // fileTooLarge を投げる。これを unsupportedFormat に丸めず理由を保持する。
            return .rejected(error is NormalizedTextCacheError ? .fileTooLarge : .unsupportedFormat)
        }
    }

    /// 画像・PDF の読み込み。サイズ上限・拒否理由・hash の規則を 2 つの形式で共有し、
    /// 最後に運び方(base64 か Data か)だけを分ける。経路ごとに上限や理由がずれると、
    /// 同じファイルが種別によって別の理由で拒否される。
    private static func loadBinary(_ inputs: Inputs, host: LoadHost) -> Outcome {
        let url = inputs.resolved.resolvingSymlinksInPath()
        if let size = inputs.fileReader.fileSize(at: url), size > host.sizeLimit(for: .binary) {
            return .rejected(.fileTooLarge)
        }
        guard let data = try? inputs.fileReader.readData(from: url) else {
            return .rejected(.unsupportedFormat)
        }
        // hash は base64 化する前の生データから取る(base64 は約 1.33 倍に膨らむため)。
        // 画像と PDF で同じファイルには同じ値が付く。
        let hash = host.contentHash(of: data)
        guard inputs.fileType == .pdf else {
            return .image(base64: data.base64EncodedString(), contentHash: hash)
        }
        // 読み込み自体は成功しているため、ここで見なければ `PDFView` が黙って空白を出す
        // (バナーも出ない)。判定は注入された probe に委ね、表示側が `PDFDocument` を
        // 作る条件と 1 つの事実を共有する。
        guard inputs.isPDFReadable(data) else { return .rejected(.damagedDocument) }
        return .pdf(data, contentHash: hash)
    }

    /// チャンク読み込み経路。先頭チャンクだけを描いて残りは追記で足す。
    ///
    /// 先頭チャンクを読んだ時点で「打ち切ったままでは表示できない」と分かったものは、
    /// ここで全量読み込みへ切り替える(`needsWholeDocument` を参照)。
    private static func loadChunked(
        _ inputs: Inputs, data: Data, host: LoadHost,
        embedLocalImages: Bool, imageEmbedder: MarkdownImageEmbedder
    ) async throws -> Outcome {
        // 先頭チャンク描画に必要な範囲だけを正規化・行分割する
        // (ファイル全体を materialize しない。100MB 級ファイルでの
        // ピークメモリ・CPU 削減のため。詳細は NormalizedTextCache 参照)。
        let cache = try NormalizedTextCache(data: data, normalizeFully: false, host: host)
        let reader = try inputs.chunkedReaderFactory(cache, inputs.fileType)
        let firstChunk = try await reader.readNextChunk()
        let truncatesTransformable = !firstChunk.isAtEnd && needsWholeDocument(
            inputs, prolog: firstChunk.text, byteCount: data.count, host: host
        )
        if truncatesTransformable {
            return try loadWhole(data: data, fileType: inputs.fileType, host: host)
        }
        if embedLocalImages, inputs.fileType == .markdown {
            // markdown もチャンク読み込みの対象になったため(Issue #307)、
            // ウォームアップは先頭チャンクに対して行う。後続チャンクの画像は
            // 追記時(applyAppend)に埋め込まれる。
            // render 経路と同じキャッシュを温めるため、同一インスタンス(本番は .shared)を経由すること。
            _ = imageEmbedder.embedLocalImages(in: firstChunk.text, baseURL: inputs.resolved)
        }
        return .chunked(
            session: reader, cache: cache,
            firstChunk: firstChunk.text, isAtEnd: firstChunk.isAtEnd
        )
    }

    /// 打ち切ったままでは表示できず、全量読み込みへ切り替えるべきかどうか(TASK-608)。
    ///
    /// XSLT 変換表示は文書全体を 1 つの構造として扱うため、先頭チャンクだけでは
    /// 必ずパースエラーになる。実際 `ViewerScriptDispatcher` / `OneShotRenderer` は
    /// `allowsXSLT: !truncation.isTruncated` を渡して変換を止めており、
    /// 1000 行(`StringChunkReader.linesPerChunk`)を超える XML は XSL があっても
    /// ソース表示に落ちていた(実測: e-Gov 法令XMLは最小の日本国憲法 1,476 行でも
    /// 該当し、この経路を一度も通らない)。
    ///
    /// 直すのは「打ち切った断片を変換する」側ではなく「変換対象を打ち切る」側。
    /// 判定をここに置くのは、`FileType.isChunkable` がファイルを見られないため
    /// (XSL の有無は拡張子から決まらない。TASK-596 と同じ理由)。
    ///
    /// 全量読み込みに切り替えると上限が `LoadShape.chunkedText`(100MB)から
    /// `LoadShape.xmlTransform`(本体 20MB / QuickLook 2MB)へ下がるため、超えるものは
    /// 切り替えず従来どおりチャンク読み込みで段階描画する —— 変換はできないが、
    /// `fileTooLarge` の空表示よりソースが読めるほうがよい。
    ///
    /// - Parameter prolog: 先頭チャンク。`<?xml-stylesheet?>` はプロローグにしか
    ///   置けないため、全文と同じ答えが出る。
    private static func needsWholeDocument(
        _ inputs: Inputs, prolog: String, byteCount: Int, host: LoadHost
    ) -> Bool {
        guard inputs.fileType == .xml, byteCount <= host.sizeLimit(for: .xmlTransform) else { return false }
        return XSLStylesheetResolver.resolve(
            xml: prolog, fileURL: inputs.resolved, fileReader: inputs.fileReader
        ) != nil
    }

    /// 全量読み込み。チャンクにできない形式(mmd/svg/html)と、XSLT で変換表示する XML が通る。
    /// 画像埋め込みのウォームアップはチャンク経路(markdown)側で行うため、ここでは不要。
    ///
    /// 上限はデコード後の大きさで見る(読む前のサイズ確認はバイト数なので、非 UTF-8 が
    /// デコードで膨らむぶんはここで捕まえる)。
    private static func loadWhole(data: Data, fileType: FileType, host: LoadHost) throws -> Outcome {
        let cache = try NormalizedTextCache(data: data, host: host)
        let limit = host.sizeLimit(for: fileType == .xml ? .xmlTransform : .wholeText)
        if cache.text.utf8.count > limit {
            return .rejected(.fileTooLarge)
        }
        let htmlTraits = fileType == .html ? HTMLTraits(
            hasDeclaredCharset: HTMLCharsetNormalizer.hasCharsetDeclaration(data),
            hasExecutableScript: HTMLScriptDetector.hasExecutableScript(cache.text)
        ) : nil
        return .text(cache.text, cache: cache, htmlTraits: htmlTraits)
    }
}
