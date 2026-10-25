import XCTest
@testable import T9Core

final class T9CoreTests: XCTestCase {
    static let lexicon: Lexicon = try! Lexicon.bundled()

    private func d(_ s: String) -> [UInt8] { Array(s.utf8) }

    /// 依次经过各键中心的理想轨迹，每段中间插值若干点
    private func path(_ keys: String, wobble: Double = 0) -> [GridPoint] {
        let centers = d(keys).map(Keypad.center(of:))
        var pts: [GridPoint] = []
        for i in 0..<(centers.count - 1) {
            let a = centers[i], b = centers[i + 1]
            for k in 0..<8 {
                let t = Double(k) / 8
                let w = wobble * sin(Double(i * 8 + k))
                pts.append(GridPoint(x: a.x + (b.x - a.x) * t + w, y: a.y + (b.y - a.y) * t - w))
            }
        }
        pts.append(centers[centers.count - 1])
        return pts
    }

    private func words(_ c: Composer, _ n: Int = 10) -> [String] {
        c.candidates.prefix(n).map(\.word)
    }

    func testKeypad() {
        XCTAssertEqual(Keypad.digits(of: "shi"), d("744"))
        XCTAssertEqual(Keypad.collapse(d("744")), d("74"))
        XCTAssertEqual(Keypad.center(of: 50), GridPoint(x: 1.5, y: 0.5))
        XCTAssertEqual(Keypad.center(of: 57), GridPoint(x: 2.5, y: 2.5))
    }

    func testLexiconLoads() {
        XCTAssertGreaterThan(Self.lexicon.entries.count, 60_000)
        XCTAssertEqual(Self.lexicon.entries.first?.word, "的")
    }

    func testResample() {
        let pts = GlideDecoder.resample([GridPoint(x: 0, y: 0), GridPoint(x: 3, y: 0)], count: 4)
        XCTAssertEqual(pts.count, 4)
        XCTAssertEqual(pts[1].x, 1, accuracy: 1e-9)
        XCTAssertEqual(pts[3].x, 3, accuracy: 1e-9)
    }

    func testTapSingleSyllable() {
        let c = Composer(lexicon: Self.lexicon)
        for k in d("64") { c.appendKey(k) }
        XCTAssertTrue(words(c, 3).contains("你"), "\(words(c))")
        XCTAssertEqual(c.preeditText, "ni")
    }

    func testTapWord() {
        let c = Composer(lexicon: Self.lexicon)
        for k in d("64426") { c.appendKey(k) }
        XCTAssertTrue(words(c, 3).contains("你好"), "\(words(c))")
    }

    func testPartialSelection() throws {
        let c = Composer(lexicon: Self.lexicon)
        for k in d("64426744543") { c.appendKey(k) }   // ni hao shi jie
        let ni = try XCTUnwrap(c.candidates.first { $0.word == "你好" && !$0.consumesAll })
        XCTAssertEqual(c.select(ni), "你好")
        XCTAssertTrue(words(c, 5).contains("世界"), "\(words(c))")
    }

    func testSyllableFilter() {
        let c = Composer(lexicon: Self.lexicon)
        for k in d("64") { c.appendKey(k) }
        XCTAssertTrue(c.pinyinOptions.contains("mi"))
        c.setSyllableFilter("mi")
        XCTAssertTrue(c.candidates.allSatisfy { $0.firstSyllable == "mi" })
        XCTAssertTrue(words(c, 3).contains("米"), "\(words(c))")
    }

    func testGlideDecodesKeySequence() {
        let hyps = GlideDecoder(lexicon: Self.lexicon).decode(path("6426", wobble: 0.08))
        // 6→4 会经过 5，所以 6426 与 65426 在几何上完全相同，由词频区分
        XCTAssertTrue(hyps.prefix(2).map(\.collapsed).contains("6426"), "\(hyps.prefix(3))")
    }

    func testGlideWholeWord() {
        let c = Composer(lexicon: Self.lexicon)
        XCTAssertTrue(c.appendGlide(path("6426", wobble: 0.08)))   // ni hao
        XCTAssertTrue(words(c).contains("你好"), "\(words(c))")
    }

    func testGlideSyllables() {
        let c = Composer(lexicon: Self.lexicon)
        c.appendGlide(path("64", wobble: 0.05))      // ni
        c.appendGlide(path("426", wobble: 0.05))     // hao
        XCTAssertTrue(words(c, 5).contains("你好"), "\(words(c))")
    }

    func testGlideThenTap() {
        let c = Composer(lexicon: Self.lexicon)
        c.appendGlide(path("74", wobble: 0.05))      // shi
        for k in d("543") { c.appendKey(k) }         // jie
        XCTAssertTrue(words(c, 5).contains("世界"), "\(words(c))")
    }

    func testDeleteAndReset() {
        let c = Composer(lexicon: Self.lexicon)
        c.appendGlide(path("64"))
        c.appendKey(50)
        c.deleteLast()
        XCTAssertEqual(c.units.count, 1)
        c.reset()
        XCTAssertFalse(c.isComposing)
        XCTAssertTrue(c.candidates.isEmpty)
    }

    func testHistoryBoost() {
        let history = UserHistory()
        let c = Composer(lexicon: Self.lexicon, history: history)
        for k in d("64") { c.appendKey(k) }
        let target = c.candidates[4]
        for _ in 0..<8 {
            _ = c.select(target)
            for k in d("64") { c.appendKey(k) }
        }
        XCTAssertEqual(c.candidates.first?.word, target.word)
    }

    func testGlidePerformance() {
        let decoder = GlideDecoder(lexicon: Self.lexicon)
        measure {
            _ = decoder.decode(path("74426953", wobble: 0.1))
        }
    }
}
