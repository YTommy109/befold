import CryptoKit
import Foundation

/// 読み込みを行うホストの種類。読み込みの振る舞い(サイズ上限・hash の計算・文字コード判定の
/// 走査量)は、すべてこの値から導く。
///
/// かつては `oneShotLoad: Bool` 1 つが、hash の省略・文字コード走査の短縮・QuickLook 用の
/// サイズ上限の 3 つを兼ねていた。そのため hash だけを省きたい `--check` が引数を渡せず、
/// 渡すと QuickLook の 2MB 上限まで受け取って GUI と判定がずれた(#812)。ホストを値に
/// することで、振る舞いごとにどのホストが同じでどれが違うかを、この型の中で決める。
///
/// **ホストを受け取る引数には既定値を置かない。** 既定値があると、新しく足したホストが
/// 渡し忘れで黙ってアプリ扱いになる。
public enum LoadHost: Sendable, CaseIterable {
    /// アプリ本体。ライブリロードで同一内容の再描画を省くため、hash を計算する。
    case app
    /// QuickLook 拡張。1 回描画のみで、appex のメモリに収めるため全量テキストの上限が小さい。
    case quickLook
    /// CLI の `--check`。「GUI で開けるか」を予測するので、上限と文字コードの判定は
    /// アプリと同じにする。違ってよいのは、判定に使わない hash を省くことだけ。
    case check

    /// 同一内容スキップ用の hash(生データの SHA256 先頭 8 バイト)。ライブリロードする
    /// アプリだけが読むので、ほかのホストでは計算せず nil を返す。テキストもバイナリも
    /// この 1 か所で作る(同じ役割の値が 2 通りに作られないようにするため)。
    public func contentHash(of data: Data) -> Int? {
        switch self {
        case .app: SHA256.hash(data: data).withUnsafeBytes { $0.load(as: Int.self) }
        case .quickLook, .check: nil
        }
    }

    /// 文字コード判定のフォールバックで走査する上限。nil は全データを走査する。
    ///
    /// QuickLook は 100MB 級のファイルを全量走査しないよう短縮する。`--check` は短縮すると
    /// 判定される文字コードが GUI と違いうる(デコード後の大きさも変わる)ので、アプリと同じ全量。
    public var encodingFallbackScanLimit: Int? {
        switch self {
        case .quickLook: TextEncoding.oneShotFallbackScanBytes
        case .app, .check: nil
        }
    }

    /// サイズ上限(バイト)。読み込みの形 × ホストの表で、上限はここにしか置かない。
    ///
    /// | 読み込みの形 | アプリ・--check | QuickLook |
    /// |---|---|---|
    /// | binary | 50MB | 50MB |
    /// | chunkedText | 100MB | 100MB |
    /// | wholeText | 10MB | 2MB |
    /// | xmlTransform | 20MB | 2MB |
    ///
    /// `.app` と `.check` は同じ case パターンで返す。別々に書くと、片方だけを変えて
    /// GUI と `--check` の判定がずれる(#812)。
    public func sizeLimit(for shape: LoadShape) -> Int {
        let megabyte = 1024 * 1024
        switch (shape, self) {
        case (.binary, _):
            return 50 * megabyte
        case (.chunkedText, _):
            // 先頭チャンクしか描画しないので、QuickLook でも 99MB が 0.33 秒・WebContent 118MB に
            // 収まる(TASK-72.6 / macOS 26.5.2)。
            return 100 * megabyte
        case (.wholeText, .app), (.wholeText, .check):
            return 10 * megabyte
        case (.xmlTransform, .app), (.xmlTransform, .check):
            // 変換後は素の HTML で描画エンジンを通らないため、全量テキストより軽い。
            // 実測(WKWebView / macOS 26.5.2、e-Gov 法令XML、パース→XSLT→サニタイズ→挿入):
            // 1.8MB→0.37 秒、5.4MB→1.05 秒 / WebContent 221MB、17.0MB→1.53 秒 / 686MB。
            // e-Gov 一括ダウンロードの実データ 1,124 件の最大が 17.0MB なので、余裕を見て 20MB。
            // 超えるものはソースのチャンク表示へ落ちる(表示できない状態にはならない)。
            return 20 * megabyte
        case (.wholeText, .quickLook), (.xmlTransform, .quickLook):
            // 全量を DOM 化するので WebContent のメモリがサイズにほぼ比例して伸びる。
            // 実測(TASK-72.6 / macOS 26.5.2): 1MB→901MB、2MB→1.57GB、4MB→2.24GB、9MB→4.17GB で、
            // 4MB 以上は 3 秒以内に描画が終わらずプレビューが空白のままになる。XML を 20MB まで
            // appex のメモリで抱えさせないため、変換表示も同じ上限にする。
            return 2 * megabyte
        }
    }
}

/// サイズ上限を決める読み込みの形。`FileType` ではなく形で分けるのは、同じ XML でも
/// XSL の有無で行指向(チャンク)と変換表示(全量)のどちらで読むかが変わるため。
public enum LoadShape: Sendable, CaseIterable {
    /// 画像・PDF。生データのまま読む。
    case binary
    /// 行指向テキスト。先頭チャンクだけを描画し、残りは追記で足す。
    case chunkedText
    /// 全量を一括で描画するテキスト(Mermaid・SVG・HTML など、チャンクにできない形式)。
    case wholeText
    /// XSLT で変換表示する XML。全量を読む。
    case xmlTransform
}
