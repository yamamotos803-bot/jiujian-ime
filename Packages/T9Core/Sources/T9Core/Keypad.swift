import Foundation

/// 九宫格坐标：以键为单位，"1" 键左上角为原点，"9" 键右下角为 (3, 3)。
public struct GridPoint: Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: GridPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// 数字键用其 ASCII 码表示（"2" = 50 … "9" = 57），方便直接拼成 String 作为字典键。
public enum Keypad {
    public static let letterKeys: [UInt8] = Array(50...57)

    public static let labels: [UInt8: String] = [
        50: "ABC", 51: "DEF", 52: "GHI", 53: "JKL",
        54: "MNO", 55: "PQRS", 56: "TUV", 57: "WXYZ",
    ]

    private static let letterToDigit: [UInt8: UInt8] = {
        var map: [UInt8: UInt8] = [:]
        for (digit, label) in labels {
            for ch in label.lowercased().utf8 {
                map[ch] = digit
            }
        }
        return map
    }()

    public static func digits(of pinyin: String) -> [UInt8] {
        pinyin.utf8.compactMap { letterToDigit[$0] }
    }

    public static func center(of digit: UInt8) -> GridPoint {
        let i = Int(digit) - 49
        return GridPoint(x: Double(i % 3) + 0.5, y: Double(i / 3) + 0.5)
    }

    /// 合并相邻的重复键：滑行时在同一个键上停留无法表达重复，例如 shi = 744 → 74。
    public static func collapse<S: Sequence>(_ digits: S) -> [UInt8] where S.Element == UInt8 {
        var out: [UInt8] = []
        for d in digits where out.last != d {
            out.append(d)
        }
        return out
    }

    public static func key<S: Sequence>(_ digits: S) -> String where S.Element == UInt8 {
        String(decoding: Array(digits), as: UTF8.self)
    }
}
