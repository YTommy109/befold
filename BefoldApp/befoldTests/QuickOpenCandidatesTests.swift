@testable import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// git 索引はスタブを注入し、走査だけ実ファイルツリーで確かめる。
struct QuickOpenCandidatesTests {
    @Test("候補を絞りながら並べても全件の安定ソートと同じ上位を返す")
    func boundedRanking() {
        let candidates = (0 ..< 230).map { index in
            QuickOpenCandidate(
                url: url("/tmp/\(index)"), displayPath: index.isMultiple(of: 5) ? "a_b" : "ab",
                origin: index.isMultiple(of: 7) ? .recent : .indexed, sortKey: String((230 - index) % 17)
            )
        }
        let set = QuickOpenCandidateSet(candidates: candidates, isTruncated: false)
        let all = set.matches(query: "ab", limit: candidates.count)
        for limit in [0, 1, 3, 50, 115, 500] {
            #expect(set.matches(query: "ab", limit: limit) == Array(all.prefix(limit)))
        }
    }

    /// `trackedFileIndex(forFileAt:)` に渡された URL を記録し、collect が起点のフォルダーの中を
    /// 問い合わせているか(= フォルダーそのものをファイルとして渡し、1 階層上で解決していないか)を検証させる。
    private final class StubGitIndex: GitFileIndexing, @unchecked Sendable {
        let tracked: [URL]?
        private(set) var requestedURL: URL?

        init(tracked: [URL]?) {
            self.tracked = tracked
        }

        func trackedFileIndex(forFileAt url: URL) -> SuffixPathIndex? {
            requestedURL = url
            return tracked.map { SuffixPathIndex(candidates: $0) }
        }
    }

    private func url(_ path: String) -> URL {
        URL(fileURLWithPath: path)
    }

    private func collect(
        root: URL,
        anchorDirectory: URL? = nil,
        tracked: [URL]?,
        recent: [URL] = [],
        bookmarks: [URL] = [],
        includingHiddenFiles: Bool = false,
        scanner: DirectoryFileScanner = DirectoryFileScanner()
    ) -> QuickOpenCandidateSet {
        QuickOpenCandidates.collect(
            root: root,
            anchorDirectory: anchorDirectory ?? root,
            gitIndex: StubGitIndex(tracked: tracked),
            scanner: scanner,
            recentURLs: recent,
            bookmarkedURLs: bookmarks,
            includingHiddenFiles: includingHiddenFiles
        )
    }

    @Test("git 索引には起点のフォルダーの中を問い合わせる(フォルダーの親で解決しない)")
    func queriesInsideAnchorDirectory() {
        let stub = StubGitIndex(tracked: [url("/repo/a.md")])
        _ = QuickOpenCandidates.collect(
            root: url("/repo"),
            anchorDirectory: url("/repo/docs"),
            gitIndex: stub,
            scanner: DirectoryFileScanner(),
            recentURLs: [],
            bookmarkedURLs: [],
            includingHiddenFiles: false
        )

        #expect(stub.requestedURL?.deletingLastPathComponent().standardizedFileURL.path == "/repo/docs")
    }

    @Test("git 索引があれば追跡ファイルを候補にする")
    func usesTrackedFilesWhenAvailable() {
        let root = url("/repo")
        let set = collect(root: root, tracked: [url("/repo/src/a.swift"), url("/repo/b.md")])

        #expect(set.candidates.map(\.displayPath) == ["b.md", "src/a.swift"])
        #expect(set.isTruncated == false)
    }

    @Test("git 管理外ならディレクトリ走査の結果を使い、打ち切りを引き継ぐ")
    func fallsBackToDirectoryScan() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        _ = try tmp.file(named: "a.md", contents: "")
        _ = try tmp.file(named: "b.md", contents: "")

        let set = collect(root: tmp.url, tracked: nil, scanner: DirectoryFileScanner(maximumCount: 1))

        #expect(set.candidates.map(\.displayPath) == ["a.md"])
        #expect(set.isTruncated)
    }

    @Test("履歴・ブックマークは索引に載っているファイルにだけ origin を付け、専用エントリは候補にしない")
    func tagsIndexedFilesAndDropsStandaloneRecentBookmark() {
        let root = url("/repo")
        let set = collect(
            root: root,
            tracked: [url("/repo/tracked.md"), url("/repo/recent.md"), url("/repo/marked.md")],
            recent: [url("/repo/recent.md"), url("/repo/gone.md")], // gone.md は索引外
            bookmarks: [url("/repo/marked.md"), url("/repo/faves.md")] // faves.md は索引外
        )

        let byPath = Dictionary(uniqueKeysWithValues: set.candidates.map { ($0.displayPath, $0.origin) })
        // 索引に載っているファイルには履歴・ブックマークの origin(=アイコン)が付く。
        #expect(byPath["recent.md"] == .recent)
        #expect(byPath["marked.md"] == .bookmark)
        #expect(byPath["tracked.md"] == .indexed)
        // 索引に無い履歴・ブックマーク専用エントリは候補に出ない。
        #expect(byPath["gone.md"] == nil)
        #expect(byPath["faves.md"] == nil)
    }

    @Test("履歴かつブックマークの索引ファイルは origin が履歴優先(時計)になる")
    func recentTakesPriorityOverBookmarkForIcon() {
        let root = url("/repo")
        let set = collect(
            root: root,
            tracked: [url("/repo/same.md")],
            recent: [url("/repo/same.md")],
            bookmarks: [url("/repo/same.md")]
        )

        #expect(set.candidates.count == 1)
        #expect(set.candidates.first?.origin == .recent)
    }

    @Test("displayPath は root からの相対、root 外は絶対パスになる")
    func buildsDisplayPaths() {
        let set = collect(
            root: url("/repo"),
            tracked: [url("/repo/src/a.swift"), url("/elsewhere/outside.md")]
        )

        let byPath = Dictionary(uniqueKeysWithValues: set.candidates.map { ($0.url, $0.displayPath) })
        #expect(byPath[url("/repo/src/a.swift")] == "src/a.swift")
        #expect(byPath[url("/elsewhere/outside.md")] == "/elsewhere/outside.md")
    }

    @Test("隠しファイルは設定に従って候補から外す")
    func honorsHiddenFilesSetting() {
        let root = url("/repo")
        let tracked = [url("/repo/visible.md"), url("/repo/.hidden.md"), url("/repo/.config/x.md")]

        let excluded = collect(root: root, tracked: tracked, includingHiddenFiles: false)
        #expect(excluded.candidates.map(\.displayPath) == ["visible.md"])

        let included = collect(root: root, tracked: tracked, includingHiddenFiles: true)
        #expect(included.candidates.count == 3)
    }

    @Test("空入力の一覧は索引に載っている履歴のみを新しい順で返す")
    func initialCandidatesOrdering() {
        let root = url("/repo")
        let set = collect(
            root: root,
            tracked: [url("/repo/r1.md"), url("/repo/r2.md"), url("/repo/tracked.md")],
            recent: [url("/repo/r1.md"), url("/repo/r2.md"), url("/repo/gone.md")],
            bookmarks: [url("/repo/tracked.md")] // ブックマークは空入力に出ない
        )

        // 履歴(索引内)を新しい順で。ブックマーク・素の索引・索引外の履歴は空入力に出ない。
        #expect(set.initialCandidates(limit: 10).map(\.displayPath) == ["r1.md", "r2.md"])
        #expect(set.initialCandidates(limit: 1).map(\.displayPath) == ["r1.md"])
    }

    @Test("fuzzy 検索では履歴の加点が同点の候補を押し上げる")
    func recentGetsScoreBonus() {
        let root = url("/repo")
        let set = collect(
            root: root,
            tracked: [url("/repo/a/x.md"), url("/repo/b/x.md")],
            recent: [url("/repo/b/x.md")]
        )

        // ファイル名が同じでスコアは同点。パス昇順なら a/x.md が先だが、履歴加点で逆転する。
        #expect(set.matches(query: "x", limit: 10).map(\.displayPath) == ["b/x.md", "a/x.md"])
    }

    @Test("同点タイブレークは事前計算した sortKey を使い、比較子は url(FS)を見ない")
    func tiebreakUsesPrecomputedSortKey() {
        // displayPath が同じ("x.md")ため fuzzy スコアは同点。url のパス順なら /a < /z で
        // b が先になるが、sortKey は逆順に振ってある。比較子が url.normalizedPathKey を
        // 計算し直していれば b→a に、保存済み sortKey を見ていれば a→b になる。
        let earlier = QuickOpenCandidate(url: url("/z/x.md"), displayPath: "x.md", origin: .indexed, sortKey: "0-first")
        let later = QuickOpenCandidate(url: url("/a/x.md"), displayPath: "x.md", origin: .indexed, sortKey: "1-second")
        let set = QuickOpenCandidateSet(candidates: [earlier, later], isTruncated: false)

        #expect(set.matches(query: "x", limit: 10).map(\.sortKey) == ["0-first", "1-second"])
    }

    @Test("collect は sortKey に正規化パスキーを事前計算して持たせる")
    func collectPrecomputesSortKey() {
        let set = collect(root: url("/repo"), tracked: [url("/repo/src/a.swift")])

        #expect(set.candidates.first?.sortKey == url("/repo/src/a.swift").normalizedPathKey)
    }

    @Test("fuzzy 検索は一致しない候補を落とし上限で打ち切る")
    func matchesFilterAndLimit() {
        let root = url("/repo")
        let set = collect(
            root: root,
            tracked: [url("/repo/alpha.md"), url("/repo/beta.md"), url("/repo/zzz.md")]
        )

        #expect(set.matches(query: "a", limit: 10).map(\.displayPath) == ["alpha.md", "beta.md"])
        #expect(set.matches(query: "a", limit: 1).map(\.displayPath) == ["alpha.md"])
    }
}
