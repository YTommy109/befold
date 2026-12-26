import ArgumentParser
@testable import BefoldCLI
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 表示オプションが「対象の文書」を必要とすることを、パース段階で強制できているかを検証する。
///
/// 表示オプションはどれも開いた窓への上書きなので、対象が無い呼び出し
/// (パス無し、または開かない --check/--bookmark)では黙って捨てるのではなくエラーにする。
/// 不可視ファイル表示も窓単位の上書き(TASK-480.3)なので例外にしない(TASK-936)。
@Suite
struct BefoldCLIOptionValidationTests {
    /// パスを要する表示フラグの実引数。表の 1 行が 1 フラグに対応する。
    private nonisolated static let documentScopedFlags: [[String]] = [
        ["--source"], ["--preview"], ["--diff"], ["--diff", "--compare", "head"], ["--new-window"], ["--line", "5"],
        ["--line-numbers"], ["--no-line-numbers"],
        ["--sidebar"], ["--no-sidebar"],
        ["--sort", "alphabetical"],
        ["--hidden-files"], ["--no-hidden-files"],
        ["--changed-only"], ["--no-changed-only"],
    ]

    @Test("パス無しで表示フラグを渡すとエラーになる", arguments: documentScopedFlags)
    func documentScopedFlagsRequirePaths(_ arguments: [String]) {
        #expect(throws: (any Error).self) {
            _ = try BefoldCLICommand.parseAsRoot(arguments)
        }
    }

    @Test("パスを付ければ表示フラグは受け付ける", arguments: documentScopedFlags)
    func documentScopedFlagsAreAcceptedWithPaths(_ arguments: [String]) throws {
        let command = try #require(
            try BefoldCLICommand.parseAsRoot(arguments + ["a.md"]) as? BefoldCLICommand
        )

        #expect(command.paths == ["a.md"])
    }

    /// --check/--bookmark はウィンドウを開かないため、表示フラグを渡しても適用先が無い
    /// (現状は黙って無視される)。パス無しと同じ「対象が無い」ケースとして弾く。
    @Test("開かない --check/--bookmark と表示フラグの併用はエラーになる", arguments: ["--check", "--bookmark"])
    func nonOpeningModesRejectDocumentScopedFlags(_ mode: String) {
        for flags in Self.documentScopedFlags {
            #expect(throws: (any Error).self) {
                _ = try BefoldCLICommand.parseAsRoot([mode] + flags + ["a.md"])
            }
        }
    }

    /// 表示モードは単一値の @Flag なので、組み合わせはパース段階で弾かれる(構造的排他)。
    @Test("--source / --preview / --diff の同時指定はエラーになる")
    func displayModeFlagsAreMutuallyExclusive() {
        for pair in [["--source", "--diff"], ["--preview", "--diff"], ["--source", "--preview"]] {
            #expect(throws: (any Error).self) {
                _ = try BefoldCLICommand.parseAsRoot(pair + ["a.md"])
            }
        }
    }

    /// `--line` は 1 つの文書の 1 行を指すので、複数パス・行に当たる要素が無い表示・0 以下は弾く。
    @Test("--line の不正な組み合わせはエラーになり、表示モード未指定ならソース表示になる")
    func lineValidation() throws {
        for arguments in [
            ["--line", "0", "a.md"], ["--line", "-1", "a.md"], ["--line", "3", "a.md", "b.md"],
            ["--line", "3", "--preview", "a.md"], ["--line", "3", "--diff", "a.md"],
        ] {
            #expect(throws: (any Error).self) { _ = try BefoldCLICommand.parseAsRoot(arguments) }
        }
        let implied = try #require(try BefoldCLICommand.parseAsRoot(["--line", "42", "a.md"]) as? BefoldCLICommand)
        #expect(implied.options.line == 42)
        #expect(implied.options.displayMode == .source)
        let explicit = try #require(
            try BefoldCLICommand.parseAsRoot(["--source", "--line", "7", "a.md"]) as? BefoldCLICommand
        )
        #expect(explicit.options == CLIOpenOptions(displayMode: .source, line: 7))
    }

    /// `--compare` の扱いは「--diff 必須」と決めた(単独指定は黙って捨てず、意図の取り違えを知らせる)。
    @Test("--compare は --diff と一緒でなければエラーになる")
    func compareRequiresDiff() throws {
        for flags in [["--compare", "head"], ["--source", "--compare", "head"], ["--preview", "--compare", "head"]] {
            #expect(throws: (any Error).self) {
                _ = try BefoldCLICommand.parseAsRoot(flags + ["a.md"])
            }
        }
        let command = try #require(
            try BefoldCLICommand.parseAsRoot(["--diff", "--compare", "default-branch", "a.md"]) as? BefoldCLICommand
        )
        #expect(command.options.displayMode == .diff)
        #expect(command.options.comparisonTarget == .defaultBranch)
    }

    /// パスがすべてディレクトリなら、--compare は一覧の窓の比較基準として単独で効く(TASK-930.8)。
    /// ファイルが混じれば従来どおり --diff 必須。
    @Test("--compare はパスがすべてディレクトリなら --diff なしで通る")
    func compareAloneIsAllowedForFolders() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "a.md", contents: "# a")

        let command = try #require(
            try BefoldCLICommand.parseAsRoot(["--compare", "head", tmp.url.path]) as? BefoldCLICommand
        )
        #expect(command.options.comparisonTarget == .head)
        #expect(throws: (any Error).self) {
            _ = try BefoldCLICommand.parseAsRoot(["--compare", "head", tmp.url.path, file.path])
        }
    }

    /// 両方が実行されて終了コードの集約が曖昧になるため、同時指定は弾く。
    @Test("--check と --bookmark の同時指定はエラーになる")
    func checkAndBookmarkCannotBeCombined() {
        #expect(throws: (any Error).self) {
            _ = try BefoldCLICommand.parseAsRoot(["--check", "--bookmark", "a.md"])
        }
    }

    @Test("requiresPaths はいずれかの指定があれば真になる")
    func requiresPathsCoversEveryField() {
        #expect(!CLIOpenOptions().requiresPaths)
        #expect(CLIOpenOptions(showHiddenFiles: true).requiresPaths)
        #expect(CLIOpenOptions(showHiddenFiles: false).requiresPaths)
        #expect(CLIOpenOptions(showChangedFilesOnly: true).requiresPaths)
        #expect(CLIOpenOptions(showChangedFilesOnly: false).requiresPaths)
        #expect(CLIOpenOptions(sortOrder: .alphabetical).requiresPaths)
        #expect(CLIOpenOptions(showLineNumbers: false).requiresPaths)
        #expect(CLIOpenOptions(displayMode: .rendered).requiresPaths)
        #expect(CLIOpenOptions(comparisonTarget: .head).requiresPaths)
        #expect(CLIOpenOptions(opensInNewWindow: true).requiresPaths)
        #expect(CLIOpenOptions(line: 3).requiresPaths)
        #expect(CLIOpenOptions(showSidebar: false).requiresPaths)
    }

    /// フィールドを足したときに、ウィンドウへの適用(ViewerDisplayOptionsApplier)の更新を
    /// 強制するためのトリップワイヤ。ここが落ちたら、増えたフィールドをオプション適用へ配線すること。
    @Test("CLIOpenOptions のフィールド集合は既知のものと一致する")
    func optionFieldsAreEnumeratedExhaustively() {
        let labels = Set(Mirror(reflecting: CLIOpenOptions()).children.compactMap(\.label))

        #expect(labels == [
            "showHiddenFiles",
            "showChangedFilesOnly",
            "sortOrder",
            "showLineNumbers",
            "displayMode",
            "comparisonTarget",
            "showSidebar",
            "line",
            "opensInNewWindow",
        ])
    }
}
