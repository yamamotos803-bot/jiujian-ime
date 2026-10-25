import Foundation

public struct GlideHypothesis: Equatable {
    /// 折叠后的数字键序列，例如 "6426"
    public let collapsed: String
    public let distance: Double
    /// 几何得分（对数尺度，越大越好，最大为 0）
    public let logScore: Double
}

/// 把手指在九宫格上划过的轨迹解码为若干可能的按键序列。
///
/// 做法与 SHARK² 的位置通道类似：轨迹和每个候选模板（依次连接各键中心的折线）
/// 都重采样为等距的 N 个点，计算平均点距，再加上起止点偏差。
/// 参数由 tools/glide_sim.py 模拟调出，两边需保持一致。
public struct GlideDecoder {
    public var sampleCount = 32
    public var endRadius = 1.25
    public var sigma = 0.18
    public var maxHypotheses = 24
    /// 与最优假设得分相差超过该值的假设被丢弃
    public var scoreWindow = 10.0

    let lexicon: Lexicon

    public init(lexicon: Lexicon) {
        self.lexicon = lexicon
    }

    public func decode(_ path: [GridPoint]) -> [GlideHypothesis] {
        guard path.count >= 2 else { return [] }
        let n = sampleCount
        let pts = Self.resample(path, count: n)
        let start = pts[0]
        let end = pts[n - 1]
        let starts = Keypad.letterKeys.filter { Keypad.center(of: $0).distance(to: start) <= endRadius }
        let ends = Keypad.letterKeys.filter { Keypad.center(of: $0).distance(to: end) <= endRadius }

        var scored: [(distance: Double, key: String)] = []
        for a in starts {
            for b in ends {
                guard let list = lexicon.templatesByEnds[Int(a) << 8 | Int(b)] else { continue }
                for tpl in list {
                    let t = Self.resample(tpl.vertices, count: n)
                    var sum = 0.0
                    for i in 0..<n {
                        sum += pts[i].distance(to: t[i])
                    }
                    let d = sum / Double(n) + 0.5 * (start.distance(to: t[0]) + end.distance(to: t[n - 1]))
                    scored.append((d, tpl.key))
                }
            }
        }
        scored.sort { $0.distance < $1.distance }

        var out: [GlideHypothesis] = []
        for item in scored.prefix(maxHypotheses) {
            let s = -(item.distance * item.distance) / (2 * sigma * sigma)
            if let best = out.first, s < best.logScore - scoreWindow { break }
            out.append(GlideHypothesis(collapsed: item.key, distance: item.distance, logScore: s))
        }
        return out
    }

    /// 把折线重采样为 count 个等距点。
    public static func resample(_ pts: [GridPoint], count n: Int) -> [GridPoint] {
        guard let first = pts.first else { return [] }
        guard pts.count > 1 else { return Array(repeating: first, count: n) }
        var total = 0.0
        for i in 1..<pts.count {
            total += pts[i - 1].distance(to: pts[i])
        }
        guard total > 0 else { return Array(repeating: first, count: n) }

        let step = total / Double(n - 1)
        var out = [first]
        out.reserveCapacity(n)
        var target = step
        var walked = 0.0
        var i = 0
        while out.count < n - 1 && i < pts.count - 1 {
            let a = pts[i]
            let b = pts[i + 1]
            let seg = a.distance(to: b)
            if walked + seg >= target {
                let t = seg > 0 ? (target - walked) / seg : 0
                out.append(GridPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                target += step
            } else {
                walked += seg
                i += 1
            }
        }
        while out.count < n {
            out.append(pts[pts.count - 1])
        }
        return out
    }
}
