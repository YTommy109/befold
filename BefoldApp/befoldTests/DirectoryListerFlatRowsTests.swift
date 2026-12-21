@testable import befold
import BefoldTestSupport
import Foundation
import Testing

/// 行の組み立てを SidebarRowBuilder へ一本化したあとも、**本番の入口**である
/// DirectoryLister.listEntries の出力が従来どおりであることの回帰テスト(TASK-361.1)。
///
/// SidebarRowBuilder 単体のテストでは足りない。あちらは builder の入出力を突き合わせる
/// だけなので、buildEntries の分割(親移動行の切り出し・並べ替えの適用範囲)を壊しても
/// 通ってしまう。特に `.alphabetical` は親移動行をマージ対象に含めない分岐があり、
/// 分離を誤ると `..` がファイル名としてソートに混ざる。
@Suite
struct DirectoryListerFlatRowsTests {
    /// `home` に一時ディレクトリ自身を渡すと、その親はホーム外になり親移動行が出ない。
    /// 親移動行を出したい場合は一時ディレクトリの親を `home` にする。
    private func makeFixture() throws -> (tmp: TempDir, dir: URL) {
        let tmp = try TempDir()
        let dir = tmp.url.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: dir.appendingPathComponent("mid"), withIntermediateDirectories: true
        )
        try Data().write(to: dir.appendingPathComponent("alpha.mmd"))
        try Data().write(to: dir.appendingPathComponent("zeta.mmd"))
        return (tmp, dir)
    }

    @Test("リンク越しの列挙でも各行のキーは個別に解決したパスと一致する")
    func enumeratedPathKeys() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let (root, alias) = try tmp.symlinkedDirectory()
        let real = root.appendingPathComponent("nested")
        let link = alias.appendingPathComponent("nested")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: false)
        let file = real.appendingPathComponent("café 日本語 #100%.txt")
        let folder = real.appendingPathComponent("folder")
        try Data().write(to: file)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let manager = FileManager.default
        try manager.createSymbolicLink(at: real.appendingPathComponent("alias"), withDestinationURL: file)
        try manager.createSymbolicLink(at: real.appendingPathComponent("alias-dir"), withDestinationURL: folder)
        try manager.createSymbolicLink(atPath: real.appendingPathComponent("broken").path, withDestinationPath: "gone")
        for directory in [real, link] {
            let rows = try #require(DirectoryLister.childEntries(
                in: directory, sortOrder: .alphabetical, showHiddenFiles: false
            ))
            #expect(rows.count == 5)
            #expect(rows.filter { $0.kind == .folder }.map(\.url.lastPathComponent) == ["alias-dir", "folder"])
            #expect(rows.contains { $0.url.lastPathComponent == "broken" && $0.kind == .file })
            for row in rows {
                #expect(row.pathKey == row.url.resolvingSymlinksInPath().path)
            }
        }
    }

    /// `resolvingSymlinksInPath` は `/private/etc` を `/etc` へ剥がすが、`/private` 自身は剥がさない。
    /// 親に名前をつなぐ速い経路だと、ここだけ子のキーが食い違う(TASK-959)。
    @Test("/private 直下の行のキーも個別に解決したパスと一致する")
    func privateRootPathKeys() throws {
        let rows = try #require(DirectoryLister.childEntries(
            in: URL(fileURLWithPath: "/private"), sortOrder: .alphabetical, showHiddenFiles: false
        ))
        #expect(rows.contains { $0.url.lastPathComponent == "etc" })
        for row in rows {
            #expect(row.pathKey == row.url.resolvingSymlinksInPath().path)
        }
    }

    @Test("foldersFirst: フォルダ→ファイルの順で全行 depth 0")
    func foldersFirstKeepsOrderAndZeroDepth() throws {
        let (tmp, dir) = try makeFixture()
        defer { withExtendedLifetime(tmp) {} }

        let entries = DirectoryLister.listing(in: dir, sortOrder: .foldersFirst).rows()

        #expect(entries.map(\.kind) == [.folder, .file, .file])
        #expect(entries.map(\.url.lastPathComponent) == ["mid", "alpha.mmd", "zeta.mmd"])
        #expect(entries.allSatisfy { $0.depth == 0 })
    }

    @Test("alphabetical: フォルダとファイルが名前順で混在し全行 depth 0")
    func alphabeticalMergesByName() throws {
        let (tmp, dir) = try makeFixture()
        defer { withExtendedLifetime(tmp) {} }

        let entries = DirectoryLister.listing(in: dir, sortOrder: .alphabetical).rows()

        #expect(entries.map(\.url.lastPathComponent) == ["alpha.mmd", "mid", "zeta.mmd"])
        #expect(entries.allSatisfy { $0.depth == 0 })
    }
}
