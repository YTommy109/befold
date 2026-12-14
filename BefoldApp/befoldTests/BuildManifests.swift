import Foundation

/// Package.swift と project.yml から、ターゲットの依存と外部パッケージの指定を読み出す。
/// 2 つの宣言のずれを `PackageProjectDependencyParityTests` が突き合わせる（TASK-954）。
///
/// 書式は両ファイルの今の書き方だけを前提にした素朴な読み取りで、汎用のパーサではない。
/// 読めなくなったら空の結果になり、テスト側の下限チェックで落ちる。
enum BuildManifests {
    /// 依存 1 件。ターゲットは `target:<名前>`、パッケージの product は `<パッケージ>/<product>` で表す。
    typealias Dependency = String

    static func appDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // befoldTests/
            .deletingLastPathComponent() // BefoldApp/
    }

    static func text(of fileName: String) throws -> String {
        try String(contentsOf: appDirectory().appendingPathComponent(fileName), encoding: .utf8)
    }

    private static func withoutComments(_ line: String) -> String {
        guard let range = line.range(of: "//") else { return line }
        return String(line[..<range.lowerBound])
    }

    private static func captures(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { match in
            (1 ..< match.numberOfRanges).compactMap { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
        }
    }

    // MARK: - Package.swift

    /// ターゲット名 → 依存の集合。`dependencies: [...]` の中の文字列をターゲット、
    /// `.product(name:package:)` を product として読む。
    static func packageDependencies() throws -> [String: Set<Dependency>] {
        let lines = try text(of: "Package.swift").components(separatedBy: .newlines).map(withoutComments)
        let targetCalls = [".target(", ".executableTarget(", ".testTarget("]
        var result: [String: Set<Dependency>] = [:]
        var current: String?
        var collecting = false
        var buffer = ""
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if targetCalls.contains(trimmed), index + 1 < lines.count {
                current = captures(#"name: "([^"]+)""#, in: lines[index + 1]).first?.first
                if let current { result[current] = [] }
                continue
            }
            guard let target = current else { continue }
            if !collecting, trimmed.hasPrefix("dependencies: [") {
                collecting = true
                buffer = ""
            }
            guard collecting else { continue }
            buffer += line + "\n"
            guard buffer.count(where: { $0 == "[" }) == buffer.count(where: { $0 == "]" }) else { continue }
            collecting = false
            result[target] = parsePackageDependencyList(buffer)
        }
        return result
    }

    private static func parsePackageDependencyList(_ list: String) -> Set<Dependency> {
        var remaining = list
        var dependencies: Set<Dependency> = []
        for match in captures(#"\.product\(name: "([^"]+)", package: "([^"]+)"\)"#, in: list) {
            dependencies.insert("\(match[1])/\(match[0])")
        }
        remaining = remaining.replacingOccurrences(
            of: #"\.product\([^)]*\)"#, with: "", options: .regularExpression
        )
        for match in captures(#""([^"]+)""#, in: remaining) {
            dependencies.insert("target:\(match[0])")
        }
        return dependencies
    }

    /// URL → `from <版>` / `exact <版>`。
    static func packagePins() throws -> [String: String] {
        let source = try text(of: "Package.swift")
        var pins: [String: String] = [:]
        for match in captures(#"\.package\(url: "([^"]+)", (from|exact): "([^"]+)"\)"#, in: source) {
            pins[match[0]] = "\(match[1]) \(match[2])"
        }
        return pins
    }

    // MARK: - project.yml

    /// ターゲット名 → 依存の集合。`- target: X` と `- package: P`（`product:` が無ければ P）を読む。
    /// `embed: true` の項目は同梱のための指定で、コンパイル時の依存ではないので外す
    /// （本体が befold-cli と QuickLook の appex を Contents へ入れる指定）。
    static func projectDependencies() throws -> [String: Set<Dependency>] {
        let lines = try text(of: "project.yml").components(separatedBy: .newlines)
        guard let start = lines.firstIndex(of: "targets:") else { return [:] }
        var result: [String: Set<Dependency>] = [:]
        var target: String?
        var inDependencies = false
        var item: [String: String] = [:]

        func flush() {
            defer { item = [:] }
            guard let target, item["embed"] != "true" else { return }
            if let name = item["target"] {
                result[target, default: []].insert("target:\(name)")
            } else if let package = item["package"] {
                result[target, default: []].insert("\(package)/\(item["product"] ?? package)")
            }
        }

        for line in lines[(start + 1)...] {
            if !line.isEmpty, !line.hasPrefix(" ") { break }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") || trimmed.isEmpty { continue }
            let indent = line.prefix { $0 == " " }.count
            if indent == 2, trimmed.hasSuffix(":") {
                flush()
                target = String(trimmed.dropLast())
                result[target ?? "", default: []] = []
                inDependencies = false
            } else if indent == 4 {
                flush()
                inDependencies = trimmed == "dependencies:"
            } else if inDependencies, indent == 6, trimmed.hasPrefix("- ") {
                flush()
                addField(String(trimmed.dropFirst(2)), to: &item)
            } else if inDependencies, indent == 8 {
                addField(trimmed, to: &item)
            }
        }
        flush()
        return result
    }

    private static func addField(_ field: String, to item: inout [String: String]) {
        let parts = field.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return }
        item[parts[0]] = parts[1]
    }

    /// URL → `from <版>` / `exact <版>`。トップレベルの `packages:` 配下を読む。
    static func projectPins() throws -> [String: String] {
        let lines = try text(of: "project.yml").components(separatedBy: .newlines)
        guard let start = lines.firstIndex(of: "packages:") else { return [:] }
        var pins: [String: String] = [:]
        var url: String?
        for line in lines[(start + 1)...] {
            if !line.isEmpty, !line.hasPrefix(" ") { break }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("url: ") {
                url = String(trimmed.dropFirst("url: ".count))
            } else if let current = url, let match = captures(#"^(from|exactVersion): "([^"]+)""#, in: trimmed).first {
                pins[current] = "\(match[0] == "exactVersion" ? "exact" : "from") \(match[1])"
                url = nil
            }
        }
        return pins
    }
}
