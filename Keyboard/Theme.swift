import UIKit

enum Theme {
    private static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    static let background = dynamic(light: UIColor(red: 0.82, green: 0.84, blue: 0.86, alpha: 1),
                                     dark: UIColor(white: 0.12, alpha: 1))
    static let key = dynamic(light: .white, dark: UIColor(white: 0.40, alpha: 1))
    static let specialKey = dynamic(light: UIColor(red: 0.67, green: 0.70, blue: 0.74, alpha: 1),
                                    dark: UIColor(white: 0.26, alpha: 1))
    static let pressedKey = dynamic(light: UIColor(white: 0.80, alpha: 1), dark: UIColor(white: 0.58, alpha: 1))
    static let keyShadow = UIColor(white: 0, alpha: 0.3)
    static let text = UIColor.label
    static let secondaryText = UIColor.secondaryLabel
    static let accent = UIColor.systemBlue
    static let trail = UIColor.systemBlue.withAlphaComponent(0.55)
}
