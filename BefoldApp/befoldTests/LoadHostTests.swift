import BefoldKit
import Foundation
import Testing

/// 読み込みの振る舞いをホストから導く表(`LoadHost`)。
@Suite
struct LoadHostTests {
    private static let megabyte = 1024 * 1024

    /// 表へ移す前の定数(ContentLoader / NormalizedTextCache / ViewerLoadPipeline に散っていた値)。
    /// 表を書き換えて上限が変わったら、ここで気づけるように値をそのまま書く。
    @Test("上限の表は、表へ移す前の値と同じ", arguments: [
        (LoadShape.binary, LoadHost.app, 50), (.binary, .quickLook, 50),
        (.chunkedText, .app, 100), (.chunkedText, .quickLook, 100),
        (.wholeText, .app, 10), (.wholeText, .quickLook, 2),
        (.xmlTransform, .app, 20), (.xmlTransform, .quickLook, 2),
    ])
    func sizeLimitsMatchThePreviousConstants(shape: LoadShape, host: LoadHost, megabytes: Int) {
        #expect(host.sizeLimit(for: shape) == megabytes * Self.megabyte)
    }

    /// `--check` は「GUI で開けるか」の予測なので、判定に効く振る舞いはアプリと揃える。
    /// QuickLook の値を受け取って GUI とずれた #812 の再発を防ぐ。
    @Test("--check の上限と文字コードの走査量はアプリと同じ", arguments: LoadShape.allCases)
    func checkMatchesAppForEveryShape(shape: LoadShape) {
        #expect(LoadHost.check.sizeLimit(for: shape) == LoadHost.app.sizeLimit(for: shape))
        #expect(LoadHost.check.encodingFallbackScanLimit == LoadHost.app.encodingFallbackScanLimit)
    }

    @Test("hash を計算するのはアプリだけ、文字コードの走査を短縮するのは QuickLook だけ")
    func hashAndEncodingScanPerHost() {
        #expect(LoadHost.allCases.filter { $0.contentHash(of: Data("x".utf8)) != nil } == [.app])
        #expect(LoadHost.allCases.filter { $0.encodingFallbackScanLimit != nil } == [.quickLook])
    }
}
