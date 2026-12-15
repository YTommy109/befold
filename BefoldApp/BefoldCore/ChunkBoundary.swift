import Foundation

/// チャンクをどこで区切ってよいかの判定方式。
/// ファイル種別ごとに「途中で切ると壊れる構造」が違うため、走査の仕方を分ける。
public enum ChunkBoundary: Sendable {
    /// 行境界だけで区切る軽量パス(コード等)。
    case lines
    /// CSV のクォート内改行を境界にしない。
    case csvQuotes
    /// markdown のブロック境界(コードフェンス外の空行)でのみ区切る。
    case markdownBlocks

    /// ファイル種別に対応する境界。この対応を 1 箇所に集約し、
    /// 読み込み経路ごとに条件が食い違わないようにする。
    public init(fileType: FileType) {
        if fileType.csvDelimiter != nil {
            self = .csvQuotes
        } else if fileType == .markdown {
            self = .markdownBlocks
        } else {
            self = .lines
        }
    }
}
