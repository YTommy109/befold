import Foundation

/// A simple LRU (Least Recently Used) cache for expensive computations.
final class LRUCache<Key: Hashable, Value> {
    private let capacity: Int
    var policy: EvictionPolicy = .leastRecentlyUsed
    private(set) var metrics = CacheMetrics()
    private var storage: [Key: Value] = [:]
    private var usageOrder: [Key] = []

    init(capacity: Int) {
        precondition(capacity > 0, "capacity must be positive")
        self.capacity = capacity
    }

    // MARK: - Inspecting

    /// The number of entries currently held.
    var count: Int { storage.count }

    /// Whether the cache holds no entries.
    var isEmpty: Bool { storage.isEmpty }

    /// Keys from the most to the least recently used.
    var keysByRecency: [Key] { usageOrder.reversed() }

    /// Looks at an entry without marking it as used.
    func peek(_ key: Key) -> Value? {
        storage[key]
    }

    // MARK: - Reading

    /// Returns the cached value and marks it as used.
    func value(for key: Key) -> Value? {
        guard let value = storage[key] else {
            metrics.recordMiss()
            return nil
        }
        metrics.recordHit()
        touch(key)
        return value
    }

    /// Returns the cached value, or computes and stores it.
    func value(for key: Key, orInsert make: () throws -> Value) rethrows -> Value {
        if let cached = value(for: key) { return cached }
        let value = try make()
        insert(value, for: key)
        return value
    }

    // MARK: - Writing

    /// Stores a value, making room for it when the cache is full.
    func insert(_ value: Value, for key: Key) {
        if storage[key] == nil && storage.count >= capacity {
            evict()
        }
        storage[key] = value
        touch(key)
    }

    /// Stores every pair in order, so the last one is the most recent.
    func insert(contentsOf pairs: [(Key, Value)]) {
        for (key, value) in pairs {
            insert(value, for: key)
        }
    }

    /// Removes one entry and returns it.
    @discardableResult
    func remove(_ key: Key) -> Value? {
        usageOrder.removeAll { $0 == key }
        return storage.removeValue(forKey: key)
    }

    /// Empties the cache.
    func removeAll() {
        storage.removeAll()
        usageOrder.removeAll()
        metrics = CacheMetrics()
    }

    /// Drops entries until at most `limit` are left.
    func trim(to limit: Int) {
        while storage.count > max(limit, 0) {
            evict()
        }
    }

    // MARK: - Bookkeeping

    private func touch(_ key: Key) {
        usageOrder.removeAll { $0 == key }
        usageOrder.append(key)
    }

    private func evict() {
        guard let victim = policy.victim(among: usageOrder) else { return }
        remove(victim)
        metrics.recordEviction()
    }
}

// MARK: - Iterating

extension LRUCache: Sequence {
    /// Visits entries from the most to the least recently used.
    func makeIterator() -> AnyIterator<(key: Key, value: Value)> {
        var keys = keysByRecency.makeIterator()
        return AnyIterator { [storage] in
            guard let key = keys.next(), let value = storage[key] else { return nil }
            return (key, value)
        }
    }
}

// MARK: - Debugging

extension LRUCache: CustomStringConvertible {
    /// Shown in the debugger and in the logs.
    var description: String {
        "LRUCache(\(count)/\(capacity), \(policy), \(metrics.summary))"
    }
}

// MARK: - Convenience

extension LRUCache {
    /// Creates a cache that already holds the given pairs.
    convenience init(capacity: Int, contents: [(Key, Value)]) {
        self.init(capacity: capacity)
        insert(contentsOf: contents)
    }

    /// Reads or writes an entry; writing `nil` removes it.
    subscript(key: Key) -> Value? {
        get { value(for: key) }
        set {
            if let newValue {
                insert(newValue, for: key)
            } else {
                remove(key)
            }
        }
    }

    /// The entries as a plain dictionary, without touching their order.
    var snapshot: [Key: Value] {
        Dictionary(uniqueKeysWithValues: map { ($0.key, $0.value) })
    }
}
