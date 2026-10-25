import Foundation

public struct LexEntry {
    public let word: String
    public let syllables: [String]
    /// 每个音节对应的数字键序列
    public let chunks: [[UInt8]]
    /// 词频分值（对数尺度）
    public let score: Double

    public var pinyin: String { syllables.joined(separator: "'") }
}

struct GlideTemplate {
    let key: String
    let vertices: [GridPoint]
}

/// 词库及其索引。按词频降序存放，索引中的列表因此也按词频降序。
public final class Lexicon {
    public let entries: [LexEntry]
    /// 首音节数字串 → 词条
    let byFirstChunk: [String: [Int]]
    /// 整词折叠后的数字串 → 词条（用于单次滑行整词匹配）
    let byCollapsed: [String: [Int]]
    /// 折叠后的音节数字串 → 原音节数字串
    let chunksByCollapsed: [String: [String]]
    /// (首键, 末键) → 滑行模板
    let templatesByEnds: [Int: [GlideTemplate]]

    public static func bundled() throws -> Lexicon {
        guard let url = Bundle.module.url(forResource: "dict", withExtension: "txt") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Lexicon(contentsOf: url)
    }

    public convenience init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        self.init(text: String(decoding: data, as: UTF8.self))
    }

    /// 每行格式：拼音1'拼音2<TAB>词<TAB>整数频率
    public init(text: String) {
        var entries: [LexEntry] = []
        entries.reserveCapacity(70_000)
        var byFirst: [String: [Int]] = [:]
        var byColl: [String: [Int]] = [:]

        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count == 3, let raw = Double(parts[2]) else { continue }
            let syllables = parts[0].split(separator: "'").map(String.init)
            let chunks = syllables.map { Keypad.digits(of: $0) }
            guard !chunks.isEmpty, chunks.allSatisfy({ !$0.isEmpty }) else { continue }

            let idx = entries.count
            entries.append(LexEntry(word: String(parts[1]), syllables: syllables, chunks: chunks, score: raw / 1000))
            byFirst[Keypad.key(chunks[0]), default: []].append(idx)
            byColl[Keypad.key(Keypad.collapse(chunks.joined())), default: []].append(idx)
        }

        var chunksByColl: [String: [String]] = [:]
        for chunk in byFirst.keys {
            chunksByColl[Keypad.key(Keypad.collapse(chunk.utf8)), default: []].append(chunk)
        }

        var templates: [Int: [GlideTemplate]] = [:]
        for key in byColl.keys {
            let digits = Array(key.utf8)
            guard digits.count >= 2 else { continue }
            let tpl = GlideTemplate(key: key, vertices: digits.map(Keypad.center(of:)))
            templates[Int(digits[0]) << 8 | Int(digits[digits.count - 1]), default: []].append(tpl)
        }

        self.entries = entries
        self.byFirstChunk = byFirst
        self.byCollapsed = byColl
        self.chunksByCollapsed = chunksByColl
        self.templatesByEnds = templates
    }
}
