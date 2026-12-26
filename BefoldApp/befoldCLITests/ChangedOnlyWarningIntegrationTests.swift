import AppKit
@testable import BefoldCLI
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// `--changed-only` を git 管理外のパスに付けたときの警告。窓は開く(終了コード 0)。
///
/// 絞り込みは git の状態が無いと働かず、全件が並ぶ。アプリから CLI へ理由を返す手段が無いので、
/// CLI が `.git` を親方向へ探して知らせる。
@Suite
@MainActor
struct ChangedOnlyWarningIntegrationTests {
    /// repo(リポジトリ)と plain(管理外)を並べたフォルダー。`.git` は存在だけを見るので空で足りる。
    private func makeTree() throws -> TempDir {
        let tmp = try TempDir()
        _ = try tmp.file(atPath: "repo/.git/HEAD", contents: "")
        _ = try tmp.file(atPath: "repo/sub/a.md", contents: "# a")
        _ = try tmp.file(atPath: "worktree/.git", contents: "gitdir: ../repo/.git/worktrees/w")
        _ = try tmp.file(atPath: "plain/b.md", contents: "# b")
        let links = [
            // 管理外からリポジトリの中を指すフォルダー。開くのは中なので警告しない。
            ("plain/into-repo", "repo/sub"),
            // リポジトリの中から外を指すファイル。一覧はリンクのある側のフォルダーなので警告しない。
            ("repo/out.md", "plain/b.md"),
            // リポジトリの中から外を指すフォルダー。開くのは外なので警告する。
            ("repo/out-dir", "plain"),
        ]
        for (link, target) in links {
            try FileManager.default.createSymbolicLink(
                at: tmp.url.appendingPathComponent(link), withDestinationURL: tmp.url.appendingPathComponent(target)
            )
        }
        return tmp
    }

    /// 警告しても、指定は変えずに転送することを毎回確かめる。
    private func run(_ paths: [String], _ options: CLIOpenOptions) async -> (code: Int32, stderr: String) {
        var stderr = ""
        let code = await CLIAppLauncher.run(
            paths: paths, options: options,
            findRunningInstance: { NSRunningApplication.current },
            forward: { _, forwarded, _ in
                #expect(forwarded == options)
                return true
            },
            writeError: { stderr += $0 }
        )
        return (code, stderr)
    }

    @Test("管理外のパスが 1 つでもあれば警告し、指定はそのまま転送する", testTimeLimit(), arguments: [
        (["repo"], false), (["repo/sub"], false), (["repo/sub/a.md"], false), (["worktree"], false),
        (["plain/into-repo"], false), (["repo/out.md"], false),
        (["repo/out-dir"], true), (["plain"], true), (["plain/b.md"], true), (["repo", "plain"], true),
    ])
    func warnsOnlyOutsideRepository(paths: [String], warns: Bool) async throws {
        let tmp = try makeTree()
        defer { withExtendedLifetime(tmp) {} }

        let result = await run(
            paths.map { tmp.url.appendingPathComponent($0).path }, CLIOpenOptions(showChangedFilesOnly: true)
        )

        #expect(result.code == 0)
        #expect(result.stderr == (warns ? CLIAppLauncher.changedOnlyNeedsRepositoryWarning : ""))
    }

    @Test("--no-changed-only と未指定では、管理外でも警告しない", testTimeLimit(), arguments: [false, nil])
    func staysQuietUnlessTurnedOn(changedOnly: Bool?) async throws {
        let tmp = try makeTree()
        defer { withExtendedLifetime(tmp) {} }

        let result = await run(
            [tmp.url.appendingPathComponent("plain").path], CLIOpenOptions(showChangedFilesOnly: changedOnly)
        )

        #expect(result.code == 0)
        #expect(result.stderr.isEmpty)
    }
}
