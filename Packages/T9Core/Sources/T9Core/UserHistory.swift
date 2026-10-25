import Foundation

/// 记录用户选过的词，让常用词排到前面。数据只保存在本机，由调用方决定存放位置。
public final class UserHistory {
    public private(set) var counts: [String: Int]
    public var maxEntries = 5000
    private let save: ([String: Int]) -> Void

    public init(counts: [String: Int] = [:], save: @escaping ([String: Int]) -> Void = { _ in }) {
        self.counts = counts
        self.save = save
    }

    public func bonus(for word: String) -> Double {
        guard let c = counts[word] else { return 0 }
        return 2.0 * log2(1 + Double(min(c, 64)))
    }

    public func record(_ word: String) {
        counts[word, default: 0] += 1
        if counts.count > maxEntries {
            // 丢掉使用次数最少的一半
            let keep = counts.sorted { $0.value > $1.value }.prefix(maxEntries / 2)
            counts = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        save(counts)
    }

    public func clear() {
        counts = [:]
        save(counts)
    }
}
