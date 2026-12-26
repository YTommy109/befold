import AppKit
import BefoldCore
import Foundation

/// GUI アプリ本体(befold.app)をプロセスとして起動する処理を抽象化する。テストで
/// 実プロセス起動を差し替えられるようにするための境界。
public protocol ProcessLaunching: Sendable {
    func launchApp(bundlePath: String) throws -> Int32
}

/// `/usr/bin/open -a <bundlePath>` で befold.app を起動する既定の実装。
public struct DefaultProcessLauncher: ProcessLaunching {
    public init() {}

    public func launchApp(bundlePath: String) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", bundlePath]
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

/// 既に起動中の befold インスタンスがあればそちらへ転送し、無ければ GUI アプリを新規起動してから
/// 転送する。`befold-cli` 実行ファイルのエントリーポイント(`BefoldCLICommand.run()`)から呼ばれる。
public enum CLIAppLauncher {
    @MainActor
    public static func launch(
        paths: [String],
        options: CLIOpenOptions,
        processLauncher: ProcessLaunching = DefaultProcessLauncher(),
        findRunningInstance: @MainActor () -> NSRunningApplication? = { CLIRequestForwarder.runningInstance() }
    ) async -> Never {
        let code = await run(
            paths: paths, options: options,
            processLauncher: processLauncher,
            findRunningInstance: findRunningInstance
        )
        exit(code)
    }

    /// 文書向けの指定をディレクトリだけに付けたときの警告。`--line` は `--source` を伴うので、
    /// どのフラグが付いたかによらず固定の 1 文にする。
    static let documentOnlyOptionsIgnoredWarning =
        "warning: --source/--preview/--diff, --line-numbers/--no-line-numbers and --line apply to files only; "
            + "ignored for folders.\n"

    /// `--changed-only` を git 管理外のパスに付けたときの知らせ。絞り込む材料が無いので全件が並ぶ
    /// (窓は開く)。本体は理由を返せないため、CLI が調べて出す(TASK-968)。
    static let changedOnlyNeedsRepositoryWarning =
        "warning: --changed-only needs a Git repository; all files are shown for paths outside one.\n"

    /// パスがあり、すべてディレクトリか。ディレクトリはその一覧の窓で開く(ADR 0013 決定 5)。
    /// ファイルが 1 つでも混じれば、文書向けの指定はそちらに効く。
    static func opensOnlyFolders(_ paths: [String]) -> Bool {
        let reader = DefaultFileReader()
        return !paths.isEmpty && paths.allSatisfy { reader.isDirectory(at: URL(fileURLWithPath: $0)) }
    }

    /// パスを開いた窓の一覧が git リポジトリの中か。**警告の要否にだけ使う。** 絞り込みが働くかは
    /// 本体が libgit2 で決めるので、扱えないリポジトリや bare を指す `.git` では答えが食い違う。
    ///
    /// ファイルは親フォルダーを取ってから symlink を解決する。一覧に出るのはリンクのある側の
    /// フォルダーで、先に解決するとリンク先のフォルダーを調べてしまう。
    private static func isInsideRepository(_ path: String) -> Bool {
        let reader = DefaultFileReader()
        let url = URL(fileURLWithPath: path)
        let folder = reader.isDirectory(at: url) ? url : url.deletingLastPathComponent()
        var directory = folder.resolvingSymlinksInPath()
        // worktree とサブモジュールの `.git` はファイルなので、種別は問わない。
        while !reader.fileExists(at: directory.appendingPathComponent(".git")) {
            guard directory.path != "/" else { return false }
            directory.deleteLastPathComponent()
        }
        return true
    }

    /// 指定の一部が効かないことの知らせ。黙って捨てない。窓は開くので、終了コードには影響しない。
    private static func warnings(paths: [String], options: CLIOpenOptions) -> [String] {
        var warnings: [String] = []
        if options.hasDocumentOnlyOptions, opensOnlyFolders(paths) {
            warnings.append(documentOnlyOptionsIgnoredWarning)
        }
        if options.showChangedFilesOnly == true, !paths.allSatisfy(isInsideRepository) {
            warnings.append(changedOnlyNeedsRepositoryWarning)
        }
        return warnings
    }

    @MainActor
    public static func run(
        paths: [String],
        options: CLIOpenOptions,
        processLauncher: ProcessLaunching = DefaultProcessLauncher(),
        findRunningInstance: @MainActor () -> NSRunningApplication? = { CLIRequestForwarder.runningInstance() },
        forward: @MainActor ([String], CLIOpenOptions, NSRunningApplication) async -> Bool = {
            await CLIRequestForwarder.forward(paths: $0, options: $1, to: $2)
        },
        resolveBundlePath: () -> String = {
            if let execPath = AppVersion.actualExecutablePath() {
                return AppVersion.bundlePath(fromExecutablePath: execPath)
            }
            return Bundle.main.bundlePath
        },
        pollInterval: TimeInterval = 0.1,
        pollTimeout: TimeInterval = 10,
        writeError: (String) -> Void = {
            FileHandle.standardError.write(Data($0.utf8))
        }
    ) async -> Int32 {
        let paths = paths.map {
            URL(fileURLWithPath: $0).standardizedFileURL.path
        }
        // アプリの stderr は端末につながらないため、ここで出す(TASK-930.8)。
        warnings(paths: paths, options: options).forEach(writeError)

        if let running = findRunningInstance() {
            if paths.isEmpty, options == CLIOpenOptions() {
                running.activate()
                return 0
            }
            return await forwardOrReportFailure(paths, options, running, forward, writeError)
        }

        let bundlePath = resolveBundlePath()
        do {
            let status = try processLauncher.launchApp(bundlePath: bundlePath)
            guard status == 0 else {
                writeError(
                    "Failed to launch app at \(bundlePath): open exited with status \(status). "
                        + "The app bundle may be missing or damaged.\n"
                )
                return status
            }
        } catch {
            writeError("Failed to launch app at \(bundlePath): \(error)\n")
            return 1
        }

        guard !paths.isEmpty || options != CLIOpenOptions() else { return 0 }

        let deadline = Date().addingTimeInterval(pollTimeout)
        var launched: NSRunningApplication?
        while launched == nil, Date() < deadline {
            try? await Task.sleep(for: .seconds(pollInterval))
            launched = findRunningInstance()
        }
        guard let destination = launched else {
            writeError("Timed out waiting for app to launch.\n")
            return 1
        }
        return await forwardOrReportFailure(paths, options, destination, forward, writeError)
    }

    @MainActor
    private static func forwardOrReportFailure(
        _ paths: [String],
        _ options: CLIOpenOptions,
        _ destination: NSRunningApplication,
        _ forward: @MainActor ([String], CLIOpenOptions, NSRunningApplication) async -> Bool,
        _ writeError: (String) -> Void
    ) async -> Int32 {
        guard await forward(paths, options, destination) else {
            writeError("Failed to forward to the running instance.\n")
            return 1
        }
        return 0
    }
}
