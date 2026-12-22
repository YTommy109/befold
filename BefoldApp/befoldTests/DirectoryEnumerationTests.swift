import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 列挙・分類・ソートと先頭対応ファイル判定の単一の実装元(BefoldKit.DirectoryEnumeration)の検証。
struct DirectoryEnumerationTests {
    private let fileReader = DefaultFileReader()

    @Test("sortedContents はフォルダとファイルを分類し、それぞれ自然順で返す")
    func sortedContentsClassifiesAndSortsNaturally() throws {
        let temp = try TempDir()
        _ = try temp.file(named: "b10.md", contents: "")
        _ = try temp.file(named: "b2.md", contents: "")
        for name in ["zdir", "adir"] {
            try FileManager.default.createDirectory(
                at: temp.url.appendingPathComponent(name), withIntermediateDirectories: true
            )
        }

        let result = try #require(
            DirectoryEnumeration.sortedContents(in: temp.url, fileReader: fileReader)
        )

        #expect(result.folders.map(\.lastPathComponent) == ["adir", "zdir"])
        #expect(result.files.map(\.lastPathComponent) == ["b2.md", "b10.md"])
    }

    @Test("列挙した属性より注入した読み手の種別を優先する")
    func respectsInjectedDirectoryClassification() throws {
        let temp = try TempDir()
        let folder = temp.url.appendingPathComponent("real-folder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let items = try #require(DirectoryEnumeration.sortedContents(in: temp.url, fileReader: InMemoryFileReader()))
        #expect(items.folders.isEmpty)
        #expect(items.files.map(\.lastPathComponent) == ["real-folder"])
    }

    @Test("同じ名前のファイルがフォルダーに変わったら次の列挙で判定し直す")
    func rereadsKindOnEachListing() throws {
        let temp = try TempDir()
        let file = try temp.file(named: "changed", contents: "")
        let before = try #require(DirectoryEnumeration.sortedContents(in: temp.url, fileReader: fileReader))
        #expect(before.files.map(\.lastPathComponent) == ["changed"])
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let after = try #require(DirectoryEnumeration.sortedContents(in: temp.url, fileReader: fileReader))
        #expect(after.folders.map(\.lastPathComponent) == ["changed"])
        #expect(after.files.isEmpty)
    }

    @Test("showHiddenFiles が false なら隠しファイルを除外し、true なら含める")
    func sortedContentsHonorsShowHiddenFiles() throws {
        let temp = try TempDir()
        _ = try temp.file(named: ".hidden.md", contents: "")
        _ = try temp.file(named: "visible.md", contents: "")

        let hidden = DirectoryEnumeration.sortedFiles(in: temp.url, fileReader: fileReader)
        #expect(hidden?.map(\.lastPathComponent) == ["visible.md"])

        let shown = DirectoryEnumeration.sortedFiles(in: temp.url, showHiddenFiles: true, fileReader: fileReader)
        #expect(shown?.map(\.lastPathComponent) == [".hidden.md", "visible.md"])
    }

    /// **列挙失敗(nil)と「空のフォルダ」(空の組)は別の値**にする。同じ値に畳むと、
    /// 呼び出し側は権限の無いフォルダを「空のフォルダ」として確定表示するしかない
    /// (TASK-404)。この 2 つは対で固定する。
    @Test("列挙できないパスでは nil を返し、空のディレクトリの空の組と区別できる")
    func sortedContentsReturnsNilForMissingDirectory() throws {
        let missing = URL(fileURLWithPath: "/nonexistent-befold-dir-\(UUID().uuidString)")
        #expect(DirectoryEnumeration.sortedContents(in: missing, fileReader: fileReader) == nil)

        let empty = try TempDir()
        let result = try #require(
            DirectoryEnumeration.sortedContents(in: empty.url, fileReader: fileReader)
        )
        #expect(result.folders.isEmpty)
        #expect(result.files.isEmpty)
    }

    /// 権限で読めないディレクトリも失敗として表現される。root 実行では chmod 000 でも
    /// 読めてしまい**逆の枝を静かに通る**ため、その場合はスキップする(実行されたかどうかが
    /// テスト結果に残るよう `.enabled(if:)` で落とす)。
    @Test("権限が無いディレクトリでも nil を返す", .enabled(if: getuid() != 0))
    func sortedContentsReturnsNilForUnreadableDirectory() throws {
        let temp = try TempDir()
        let locked = temp.url.appendingPathComponent("locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        // TempDir の後始末が失敗しないよう、判定後に必ず戻す。
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: locked.path
            )
        }

        #expect(DirectoryEnumeration.sortedContents(in: locked, fileReader: fileReader) == nil)
    }

    @Test("ダングリングシンボリックリンクも files に算入する")
    func sortedFilesIncludesDanglingSymlink() throws {
        let temp = try TempDir()
        try FileManager.default.createSymbolicLink(
            at: temp.url.appendingPathComponent("dangling.mmd"),
            withDestinationURL: temp.url.appendingPathComponent("missing-target.mmd")
        )

        let files = DirectoryEnumeration.sortedFiles(in: temp.url, fileReader: fileReader)
        #expect(files?.map(\.lastPathComponent) == ["dangling.mmd"])
    }

    @Test("resolveFileToOpen は対応形式を優先し、無ければ先頭ファイルへフォールバックする")
    func resolveFileToOpenPrefersSupportedThenFallsBack() throws {
        let supportedDir = try TempDir()
        _ = try supportedDir.file(named: "a.txt", contents: "")
        _ = try supportedDir.file(named: "b.md", contents: "")
        #expect(
            SupportedFileResolver.resolveFileToOpen(at: supportedDir.url, fileReader: fileReader)?
                .lastPathComponent == "b.md"
        )

        let unsupportedDir = try TempDir()
        _ = try unsupportedDir.file(named: "z.bin", contents: "")
        _ = try unsupportedDir.file(named: "a.bin", contents: "")
        #expect(
            SupportedFileResolver.resolveFileToOpen(at: unsupportedDir.url, fileReader: fileReader)?
                .lastPathComponent == "a.bin"
        )
    }

    @Test("ソート済み 2 列のマージは、連結してソートし直した並びと一致する")
    func mergeMatchesFullSort() throws {
        // 数字の桁・大文字小文字・非 ASCII・拡張子の有無を混ぜ、localizedStandardCompare の
        // 効き方が並びに出るようにする。フォルダー側とファイル側が交互に来る組にしている。
        let folderNames = ["Apple", "file2", "ふぉるだ", "z-dir", "項目10"]
        let fileNames = ["apple.md", "file10.md", "file2.md", "ふぁいる.md", "項目2.md"]
        let temp = try TempDir()
        for name in folderNames {
            let folder = temp.url.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        for name in fileNames {
            _ = try temp.file(named: name, contents: "")
        }
        // 同じ名前をすべてファイルにすると、列挙が全体を 1 列として並べる。
        let flat = try TempDir()
        for name in folderNames + fileNames {
            _ = try flat.file(named: name, contents: "")
        }

        let listed = try #require(DirectoryEnumeration.sortedContents(in: temp.url, fileReader: fileReader))
        let fullSort = try #require(DirectoryEnumeration.sortedContents(in: flat.url, fileReader: fileReader)).files
        let merged = [URL].mergedByFileName(listed.folders, listed.files, name: \.lastPathComponent)

        #expect(merged.map(\.lastPathComponent) == fullSort.map(\.lastPathComponent))
        #expect(merged.count == folderNames.count + fileNames.count)
    }

    @Test("マージは片側が空でも、もう片側の並びをそのまま返す")
    func mergeHandlesEmptySide() {
        let base = URL(fileURLWithPath: "/tmp/merge-by-file-name")
        let files = ["a.md", "b.md"].map { base.appendingPathComponent($0) }

        #expect([URL].mergedByFileName([], files, name: \.lastPathComponent) == files)
        #expect([URL].mergedByFileName(files, [], name: \.lastPathComponent) == files)
        #expect([URL].mergedByFileName([], [], name: \.lastPathComponent).isEmpty)
    }
}
