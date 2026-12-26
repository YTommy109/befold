#!/usr/bin/env bash
# scripts/make-git-demo-repo.sh
#
# 配布サイトの git 機能スクリーンショット用に、使い捨ての git リポジトリを作る。
#
# 既存 6 枚は sample/ 配下の実ファイルを撮っているが、git のスクリーンショット
# （差分表示・サイドバーのステータスバッジ）には「ブランチでの変更 / staged /
# unstaged / untracked が同時に揃ったワークツリー」が要る。befold 自身の
# リポジトリを汚さずに再現するため、専用のリポジトリをここで組み立てる。
#
# 生成される状態:
#   main                        … LRUCache のサンプル一式
#   feature/eviction-policy     … LRUCache.swift / EvictionPolicy.swift を変更（branchModified）
#   Sources/Metrics.swift       … unstaged
#   Sources/Store.swift         … staged
#   Sources/TTLPolicy.swift     … untracked
#
# 使い方: scripts/make-git-demo-repo.sh [出力先]
#   出力先の既定は "${TMPDIR:-/tmp}/befold-git-demo/lru-cache"。
#   既存ディレクトリは毎回消して作り直す（撮影のたびに同じ状態にするため）。
#   生成したパスを標準出力へ 1 行で返す。
#   LRU_CACHE_DIR を渡すと、LRUCache.swift をそこの LRUCache.before.swift / LRUCache.after.swift に
#   差し替える（紹介動画では、変更箇所が離れた長いファイルが要る。scripts/review-video/）。
set -euo pipefail

target="${1:-${TMPDIR:-/tmp}/befold-git-demo/lru-cache}"
rm -rf "$target"
mkdir -p "$target/Sources" "$target/Tests"
cd "$target"

git init -q -b main
git config user.email "demo@example.com"
git config user.name "befold demo"

cat > README.md <<'EOF'
# LRUCache

A small least-recently-used cache for expensive computations.
EOF

cat > Sources/LRUCache.swift <<'EOF'
import Foundation

/// A simple LRU (Least Recently Used) cache for expensive computations.
final class LRUCache<Key: Hashable, Value> {
    private let capacity: Int
    private var storage: [Key: Value] = [:]
    private var usageOrder: [Key] = []

    init(capacity: Int) {
        precondition(capacity > 0, "capacity must be positive")
        self.capacity = capacity
    }

    func value(for key: Key) -> Value? {
        guard let value = storage[key] else { return nil }
        touch(key)
        return value
    }

    func insert(_ value: Value, for key: Key) {
        if storage[key] == nil && storage.count >= capacity {
            evictLeastRecentlyUsed()
        }
        storage[key] = value
        touch(key)
    }

    private func touch(_ key: Key) {
        usageOrder.removeAll { $0 == key }
        usageOrder.append(key)
    }

    private func evictLeastRecentlyUsed() {
        guard !usageOrder.isEmpty else { return }
        let oldest = usageOrder.removeFirst()
        storage.removeValue(forKey: oldest)
    }
}
EOF

cat > Sources/EvictionPolicy.swift <<'EOF'
import Foundation

/// Decides which entry leaves the cache when it is full.
enum EvictionPolicy {
    case leastRecentlyUsed
    case leastFrequentlyUsed

    var description: String {
        switch self {
        case .leastRecentlyUsed: "LRU"
        case .leastFrequentlyUsed: "LFU"
        }
    }
}
EOF

cat > Sources/Metrics.swift <<'EOF'
import Foundation

/// Counts hits and misses so callers can tune the capacity.
struct CacheMetrics {
    private(set) var hits = 0
    private(set) var misses = 0
    private(set) var evictions = 0

    /// Share of lookups that were served from the cache, in the range 0...1.
    var hitRate: Double {
        let total = hits + misses
        return total == 0 ? 0 : Double(hits) / Double(total)
    }

    /// One-line summary for the benchmark output.
    var summary: String {
        let percentage = Int((hitRate * 100).rounded())
        return "\(hits) hits / \(misses) misses (\(percentage)%), \(evictions) evicted"
    }

    mutating func recordHit() { hits += 1 }
    mutating func recordMiss() { misses += 1 }
    mutating func recordEviction() { evictions += 1 }
}
EOF

cat > Sources/Store.swift <<'EOF'
import Foundation

/// Thread-safe wrapper around the cache storage.
final class Store<Key: Hashable, Value> {
    private var entries: [Key: Value] = [:]
    private let lock = NSLock()

    func read(_ key: Key) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func write(_ value: Value, for key: Key) {
        lock.lock()
        defer { lock.unlock() }
        entries[key] = value
    }
}
EOF

cat > Tests/LRUCacheTests.swift <<'EOF'
import Testing

@Test("evicts the least recently used entry")
func evictsLeastRecentlyUsed() {
    let cache = LRUCache<String, Int>(capacity: 2)
    cache.insert(1, for: "a")
    cache.insert(2, for: "b")
    _ = cache.value(for: "a")
    cache.insert(3, for: "c")
    #expect(cache.value(for: "b") == nil)
}
EOF

# --- レンダリング差分（Markdown・CSV）と幅の広い CSV の題材 ---
mkdir -p docs

cat > docs/design.md <<'EOF'
# Cache Design

## Goals

- Keep the results of expensive computations in memory
- Bound memory by the number of entries, not by bytes

## Eviction

When the cache is full, it drops the least recently used entry.

| Setting  | Default |
| -------- | ------- |
| capacity | 128     |

## Open Questions

- Should entries expire after a fixed time?
EOF

# 数値列は桁数をばらす。befold は「全セルが同じ桁数(4 桁以上)」の列を固定長のコードとみなして
# 桁区切りを入れないので、揃えると一部の列だけ区切られない絵になる(csv-columns.ts の fixed-width)。
cat > docs/benchmarks.csv <<'EOF'
policy,capacity,requests,hits,misses,hit_rate
LRU,64,1000,701,299,0.701
LRU,128,10000,8125,1875,0.813
LRU,256,20000,17780,2220,0.889
LRU,512,50000,46000,4000,0.920
EOF

# 列が多く、メモ欄の長い CSV。列幅が内容で決まり、横スクロールと省略記号が出る様子を撮る。
# メモ欄は窓の中で切り取られて省略記号が写るよう、前のほうの列に置く。
{
    echo "run,date,policy,capacity,notes,machine,os,warmup,requests,hits,misses,evictions,hit_rate,p50_us,p90_us,p99_us,max_us,memory_mb"
    notes=(
        "baseline run on a cold cache; the first 500 requests are excluded from the latency figures"
        "same workload with the capacity doubled to see where the hit rate levels off"
        "repeated after a reboot to rule out thermal throttling from the previous run"
        "skewed key distribution (Zipf s=1.1), closer to the access pattern seen in production"
        "LFU for comparison; misses rise while the working set is still shifting"
        "long-tail workload with many one-off keys that never repeat"
    )
    policies=(LRU LRU LRU LRU LFU LFU)
    for i in $(seq 1 24); do
        k=$(((i - 1) % 6))
        capacity=$((64 << ((i - 1) % 4)))
        # 桁数を行ごとにばらす(benchmarks.csv と同じ理由)
        requests=$((5000 * (1 + (i - 1) % 4)))
        rate=$((700 + (i * 137) % 250))
        hits=$((requests * rate / 1000))
        misses=$((requests - hits))
        printf '%d,2026-11-%02d,%s,%d,"%s",mac-mini-m4,macOS 15.2,500,%d,%d,%d,%d,0.%03d,%d,%d,%d,%d,%d.%d\n' \
            "$i" "$(((i - 1) % 28 + 1))" "${policies[$k]}" "$capacity" "${notes[$k]}" "$requests" "$hits" "$misses" \
            "$((misses / 3))" "$rate" "$((38 + i % 7))" "$((95 + i * 3 % 40))" \
            "$((410 + i * 17 % 300))" "$((800 + i * 97 % 2200))" "$((12 + capacity / 32))" "$((i % 10))"
    done
} > docs/benchmark-runs.csv

[ -z "${LRU_CACHE_DIR:-}" ] || cp "$LRU_CACHE_DIR/LRUCache.before.swift" Sources/LRUCache.swift

git add -A
git commit -qm "Add LRU cache"

# --- ブランチでの変更（サイドバーでは branchModified、差分表示の題材になる）---
git checkout -q -b feature/eviction-policy

cat > Sources/LRUCache.swift <<'EOF'
import Foundation

/// A simple LRU (Least Recently Used) cache for expensive computations.
final class LRUCache<Key: Hashable, Value> {
    private let capacity: Int
    private let policy: EvictionPolicy
    private var storage: [Key: Value] = [:]
    private var usageOrder: [Key] = []
    private(set) var metrics = CacheMetrics()

    init(capacity: Int, policy: EvictionPolicy = .leastRecentlyUsed) {
        precondition(capacity > 0, "capacity must be positive")
        self.capacity = capacity
        self.policy = policy
    }

    func value(for key: Key) -> Value? {
        guard let value = storage[key] else {
            metrics.recordMiss()
            return nil
        }
        metrics.recordHit()
        touch(key)
        return value
    }

    func insert(_ value: Value, for key: Key) {
        if storage[key] == nil && storage.count >= capacity {
            evictLeastRecentlyUsed()
        }
        storage[key] = value
        touch(key)
    }

    private func touch(_ key: Key) {
        usageOrder.removeAll { $0 == key }
        usageOrder.append(key)
    }

    private func evictLeastRecentlyUsed() {
        guard let victim = policy.victim(among: usageOrder) else { return }
        usageOrder.removeAll { $0 == victim }
        storage.removeValue(forKey: victim)
    }
}
EOF

cat > Sources/EvictionPolicy.swift <<'EOF'
import Foundation

/// Decides which entry leaves the cache when it is full.
enum EvictionPolicy {
    case leastRecentlyUsed
    case leastFrequentlyUsed

    /// The key that should leave the cache next, or nil when nothing can be evicted.
    func victim<Key>(among usageOrder: [Key]) -> Key? {
        switch self {
        case .leastRecentlyUsed: usageOrder.first
        case .leastFrequentlyUsed: usageOrder.last
        }
    }

    var description: String {
        switch self {
        case .leastRecentlyUsed: "LRU"
        case .leastFrequentlyUsed: "LFU"
        }
    }
}
EOF

cat > docs/design.md <<'EOF'
# Cache Design

## Goals

- Keep the results of expensive computations in memory
- Bound memory by the number of entries, not by bytes

## Eviction

When the cache is full, it asks its eviction policy which entry to drop. LRU drops the least recently used entry; LFU drops the least frequently used one.

```mermaid
flowchart LR
    insert[insert] --> full{full?}
    full -- yes --> policy[policy.victim] --> drop[drop entry]
    full -- no --> store[store entry]
    drop --> store
```

| Setting  | Default |
| -------- | ------- |
| capacity | 128     |
| policy   | LRU     |

## Metrics

`CacheMetrics` counts hits, misses and evictions, so the capacity can be tuned from real numbers.
EOF

cat > docs/benchmarks.csv <<'EOF'
policy,capacity,requests,hits,misses,hit_rate
LRU,64,1000,701,299,0.701
LRU,128,10000,8142,1858,0.814
LRU,256,20000,17780,2220,0.889
LFU,64,1000,674,326,0.674
LFU,128,10000,7981,2019,0.798
EOF

[ -z "${LRU_CACHE_DIR:-}" ] || cp "$LRU_CACHE_DIR/LRUCache.after.swift" Sources/LRUCache.swift

git commit -qam "Make the eviction policy pluggable"

# --- unstaged ---
cat > Sources/Metrics.swift <<'EOF'
import Foundation

/// Counts hits and misses so callers can tune the capacity.
struct CacheMetrics {
    private(set) var hits = 0
    private(set) var misses = 0
    private(set) var evictions = 0

    /// Share of lookups that were served from the cache, in the range 0...1.
    var hitRate: Double {
        let total = hits + misses
        return total == 0 ? 0 : Double(hits) / Double(total)
    }

    /// One-line summary for the benchmark output.
    var summary: String {
        let percentage = Int((hitRate * 100).rounded())
        return "\(hits) hits / \(misses) misses (\(percentage)%), \(evictions) evicted"
    }

    /// Resets the counters between benchmark runs.
    mutating func reset() {
        hits = 0
        misses = 0
        evictions = 0
    }

    mutating func recordHit() { hits += 1 }
    mutating func recordMiss() { misses += 1 }
    mutating func recordEviction() { evictions += 1 }
}
EOF

# --- staged ---
cat > Sources/Store.swift <<'EOF'
import Foundation

/// Thread-safe wrapper around the cache storage.
final class Store<Key: Hashable, Value> {
    private var entries: [Key: Value] = [:]
    private let lock = NSLock()

    func read(_ key: Key) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func remove(_ key: Key) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeValue(forKey: key)
    }

    func write(_ value: Value, for key: Key) {
        lock.lock()
        defer { lock.unlock() }
        entries[key] = value
    }
}
EOF
git add Sources/Store.swift

# --- untracked ---
cat > Sources/TTLPolicy.swift <<'EOF'
import Foundation

/// Expires entries after a fixed lifetime, independent of usage.
struct TTLPolicy {
    let lifetime: TimeInterval

    func isExpired(insertedAt date: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(date) > lifetime
    }
}
EOF

echo "$target"
