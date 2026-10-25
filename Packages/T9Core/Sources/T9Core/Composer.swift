import Foundation

public enum InputUnit: Equatable {
    /// 点击一个字母键（"2"…"9" 的 ASCII 码）
    case key(UInt8)
    /// 分词符
    case separator
    /// 一次滑行，附带解码出的按键序列假设
    case glide([GlideHypothesis])
}

public struct Candidate: Equatable {
    public let word: String
    /// 与输入对应的拼音，用于显示
    public let pinyin: String
    public let firstSyllable: String
    /// 选中后从输入开头消耗掉的输入单元数
    public let consumedUnits: Int
    public let consumesAll: Bool
    public let score: Double
}

/// 输入组合器：保存当前的点击/滑行输入，计算候选词。
public final class Composer {
    public let lexicon: Lexicon
    public let history: UserHistory?
    public var glideDecoder: GlideDecoder

    public private(set) var units: [InputUnit] = []
    public private(set) var candidates: [Candidate] = []
    /// 可供用户指定的首音节（左侧拼音栏）
    public private(set) var pinyinOptions: [String] = []
    /// 用户在拼音栏里指定的首音节
    public private(set) var syllableFilter: String?
    public private(set) var preeditText = ""

    public var maxCandidates = 150
    public var completionPenalty = 2.5

    public var isComposing: Bool { !units.isEmpty }

    public init(lexicon: Lexicon, history: UserHistory? = nil) {
        self.lexicon = lexicon
        self.history = history
        self.glideDecoder = GlideDecoder(lexicon: lexicon)
    }

    // MARK: - 输入

    public func appendKey(_ digit: UInt8) {
        guard Keypad.letterKeys.contains(digit) else { return }
        units.append(.key(digit))
        update()
    }

    public func appendSeparator() {
        guard let last = units.last, last != .separator else { return }
        units.append(.separator)
        update()
    }

    /// 返回 false 表示轨迹无法识别（没有加入输入）
    @discardableResult
    public func appendGlide(_ path: [GridPoint]) -> Bool {
        let hyps = glideDecoder.decode(path)
        guard !hyps.isEmpty else { return false }
        units.append(.glide(hyps))
        update()
        return true
    }

    public func deleteLast() {
        guard !units.isEmpty else { return }
        units.removeLast()
        update()
    }

    public func reset() {
        units = []
        update()
    }

    public func setSyllableFilter(_ syllable: String?) {
        syllableFilter = syllable
        candidates = computeCandidates(filter: syllable)
        preeditText = makePreedit()
    }

    /// 选中候选词，返回应上屏的文字。剩余输入继续留在组合中。
    public func select(_ candidate: Candidate) -> String {
        history?.record(candidate.word)
        units.removeFirst(min(candidate.consumedUnits, units.count))
        while units.first == .separator {
            units.removeFirst()
        }
        update()
        return candidate.word
    }

    /// 回车时上屏的原始字母
    public var rawText: String {
        preeditText.replacingOccurrences(of: "'", with: "")
    }

    // MARK: - 候选计算

    private func update() {
        syllableFilter = nil
        candidates = computeCandidates(filter: nil)
        var seen = Set<String>()
        pinyinOptions = candidates.compactMap { c in
            seen.insert(c.firstSyllable).inserted ? c.firstSyllable : nil
        }
        if pinyinOptions.count > 24 {
            pinyinOptions = Array(pinyinOptions.prefix(24))
        }
        preeditText = makePreedit()
    }

    enum Segment {
        case tap(digits: [UInt8], unitStart: Int)
        case glide(scores: [String: Double], ordered: [String], unitStart: Int)

        var unitStart: Int {
            switch self {
            case let .tap(_, start), let .glide(_, _, start): return start
            }
        }
    }

    struct Match {
        var geo: Double
        var segment: Int
        var offset: Int
        var completion: Bool
        var display: [String]

        func consumesMore(than other: Match) -> Bool {
            if segment != other.segment { return segment > other.segment }
            if offset != other.offset { return offset > other.offset }
            if completion != other.completion { return !completion }
            return geo > other.geo
        }
    }

    func buildSegments() -> [Segment] {
        var segs: [Segment] = []
        var tap: [UInt8] = []
        var tapStart = 0
        func flush() {
            if !tap.isEmpty {
                segs.append(.tap(digits: tap, unitStart: tapStart))
                tap = []
            }
        }
        for (idx, unit) in units.enumerated() {
            switch unit {
            case let .key(d):
                if tap.isEmpty { tapStart = idx }
                tap.append(d)
            case .separator:
                flush()
            case let .glide(hyps):
                flush()
                var scores: [String: Double] = [:]
                for h in hyps where scores[h.collapsed] == nil {
                    scores[h.collapsed] = h.logScore
                }
                segs.append(.glide(scores: scores, ordered: hyps.map(\.collapsed), unitStart: idx))
            }
        }
        flush()
        return segs
    }

    private func gatherEntries(_ segs: [Segment]) -> [Int] {
        var picked = Set<Int>()
        var out: [Int] = []
        func add<C: Collection>(_ list: C?) where C.Element == Int {
            guard let list else { return }
            for i in list where picked.insert(i).inserted {
                out.append(i)
            }
        }

        switch segs[0] {
        case let .tap(digits, _):
            for len in 1...min(6, digits.count) {
                add(lexicon.byFirstChunk[Keypad.key(digits[0..<len])]?.prefix(2000))
            }
            if segs.count == 1 {
                for (chunk, list) in lexicon.byFirstChunk
                where chunk.utf8.count > digits.count && chunk.utf8.starts(with: digits) {
                    add(list.prefix(300))
                }
            }
        case let .glide(_, ordered, _):
            if segs.count == 1 {
                for key in ordered {
                    add(lexicon.byCollapsed[key]?.prefix(500))
                }
            } else {
                for key in ordered.prefix(8) {
                    let digits = Array(key.utf8)
                    for len in 1...digits.count {
                        for chunk in lexicon.chunksByCollapsed[Keypad.key(digits[0..<len])] ?? [] {
                            add(lexicon.byFirstChunk[chunk]?.prefix(1500))
                        }
                    }
                }
            }
        }
        return out
    }

    func match(_ e: LexEntry, _ segs: [Segment], i: Int, j: Int, o: Int, geo: Double, display: [String]) -> Match? {
        let n = e.chunks.count
        if i == n {
            return Match(geo: geo, segment: j, offset: o, completion: false, display: display)
        }
        if j == segs.count {
            // 输入已用完而词还有剩余音节：仅当最后是点击输入时作为联想补全
            if case .tap = segs[j - 1] {
                return Match(geo: geo, segment: j, offset: 0, completion: true, display: display)
            }
            return nil
        }

        let chunk = e.chunks[i]
        switch segs[j] {
        case let .tap(digits, _):
            let remaining = digits.count - o
            if chunk.count <= remaining && digits[o..<(o + chunk.count)].elementsEqual(chunk) {
                let next = o + chunk.count
                let done = next == digits.count
                return match(e, segs, i: i + 1, j: done ? j + 1 : j, o: done ? 0 : next,
                             geo: geo, display: display + [e.syllables[i]])
            }
            if j == segs.count - 1 && chunk.count > remaining && chunk.starts(with: digits[o...]) {
                let partial = String(e.syllables[i].prefix(remaining))
                return Match(geo: geo, segment: segs.count, offset: 0, completion: true, display: display + [partial])
            }
            return nil

        case let .glide(scores, _, _):
            var best: Match?
            var acc: [UInt8] = []
            for k in i..<n {
                acc.append(contentsOf: e.chunks[k])
                guard let g = scores[Keypad.key(Keypad.collapse(acc))] else { continue }
                if let r = match(e, segs, i: k + 1, j: j + 1, o: 0, geo: geo + g,
                                 display: display + e.syllables[i...k]) {
                    if best.map({ r.consumesMore(than: $0) }) ?? true {
                        best = r
                    }
                }
            }
            return best
        }
    }

    func computeCandidates(filter: String?) -> [Candidate] {
        let segs = buildSegments()
        guard !segs.isEmpty else { return [] }

        var full: [Candidate] = []
        var partial: [Candidate] = []
        for idx in gatherEntries(segs) {
            let e = lexicon.entries[idx]
            if let filter, e.syllables[0] != filter { continue }
            guard let m = match(e, segs, i: 0, j: 0, o: 0, geo: 0, display: []) else { continue }

            let consumesAll = m.segment == segs.count
            let consumed: Int
            if consumesAll {
                consumed = units.count
            } else {
                consumed = segs[m.segment].unitStart + m.offset
            }
            var score = e.score + m.geo + (history?.bonus(for: e.word) ?? 0)
            if m.completion { score -= completionPenalty }
            let c = Candidate(word: e.word, pinyin: m.display.joined(separator: "'"),
                              firstSyllable: e.syllables[0], consumedUnits: consumed,
                              consumesAll: consumesAll, score: score)
            if consumesAll { full.append(c) } else { partial.append(c) }
        }

        full.sort { $0.score > $1.score }
        partial.sort {
            $0.consumedUnits != $1.consumedUnits ? $0.consumedUnits > $1.consumedUnits : $0.score > $1.score
        }

        var seen = Set<String>()
        var out: [Candidate] = []
        for c in full + partial where seen.insert(c.word).inserted {
            out.append(c)
            if out.count >= maxCandidates { break }
        }
        return out
    }

    private func makePreedit() -> String {
        guard let top = candidates.first else {
            return remainingText(from: 0)
        }
        if top.consumesAll { return top.pinyin }
        let rest = remainingText(from: top.consumedUnits)
        return rest.isEmpty ? top.pinyin : top.pinyin + "'" + rest
    }

    private func remainingText(from start: Int) -> String {
        var s = ""
        for unit in units.dropFirst(start) {
            switch unit {
            case let .key(d): s += String(Character(UnicodeScalar(d)))
            case .separator: s += "'"
            case .glide: s += "~"
            }
        }
        return s
    }
}
