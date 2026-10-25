import UIKit

/// 单个按键的外观。按键本身不接收触摸，由 KeyAreaView 统一处理（这样才能做跨键滑行）。
final class KeyCap: UIView {
    enum Kind {
        case letter(UInt8)
        case separator
        case delete
        case clear
        case returnKey
        case space
        case symbols
        case numbers
        case back
        case globe
        case insert(String)
    }

    let kind: Kind
    let titleLabel = UILabel()
    let subtitleLabel = UILabel()
    let isSpecial: Bool
    var cell: (col: Int, row: Int, colSpan: Int, rowSpan: Int)

    var isHighlighted = false {
        didSet { updateColors() }
    }

    init(kind: Kind, title: String, subtitle: String? = nil, special: Bool,
         col: Int, row: Int, colSpan: Int = 1, rowSpan: Int = 1) {
        self.kind = kind
        self.isSpecial = special
        self.cell = (col, row, colSpan, rowSpan)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 6
        layer.shadowColor = Theme.keyShadow.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowOpacity = 1
        layer.shadowRadius = 0

        titleLabel.text = title
        titleLabel.textAlignment = .center
        titleLabel.textColor = Theme.text
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.6
        if case .letter = kind {
            titleLabel.font = .systemFont(ofSize: 20, weight: .regular)
        } else {
            titleLabel.font = .systemFont(ofSize: 16, weight: .regular)
        }
        addSubview(titleLabel)

        if let subtitle {
            subtitleLabel.text = subtitle
            subtitleLabel.font = .systemFont(ofSize: 10)
            subtitleLabel.textColor = Theme.secondaryText
            subtitleLabel.textAlignment = .center
            addSubview(subtitleLabel)
        }
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if subtitleLabel.superview != nil {
            subtitleLabel.frame = CGRect(x: 0, y: 4, width: bounds.width, height: 12)
            titleLabel.frame = CGRect(x: 4, y: 12, width: bounds.width - 8, height: bounds.height - 16)
        } else {
            titleLabel.frame = bounds.insetBy(dx: 4, dy: 2)
        }
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateColors()
    }

    private func updateColors() {
        let base = isSpecial ? Theme.specialKey : Theme.key
        backgroundColor = (isHighlighted ? Theme.pressedKey : base).resolvedColor(with: traitCollection)
        layer.shadowColor = Theme.keyShadow.cgColor
    }
}

/// 竖向可滚动的列表：左侧标点栏 / 拼音选择栏。
final class ListColumnView: UIView {
    var onTap: ((Int) -> Void)?
    var visibleRows: CGFloat = 4

    private let background = UIView()
    private let scroll = UIScrollView()
    private var buttons: [UIButton] = []
    private var items: [String] = []
    private var selected: Int?

    override init(frame: CGRect) {
        super.init(frame: frame)
        background.layer.cornerRadius = 6
        background.backgroundColor = Theme.specialKey
        addSubview(background)
        scroll.showsVerticalScrollIndicator = false
        scroll.delaysContentTouches = false
        background.addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(items: [String], selected: Int?) {
        let reset = items != self.items
        self.items = items
        self.selected = selected
        if reset {
            buttons.forEach { $0.removeFromSuperview() }
            buttons = items.enumerated().map { (i, title) -> UIButton in
                let b = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in self?.onTap?(i) })
                b.setTitle(title, for: .normal)
                b.titleLabel?.font = .systemFont(ofSize: 16)
                b.titleLabel?.adjustsFontSizeToFitWidth = true
                b.setTitleColor(Theme.secondaryText, for: .highlighted)
                scroll.addSubview(b)
                return b
            }
            scroll.contentOffset = .zero
        }
        for (i, b) in buttons.enumerated() {
            b.setTitleColor(i == selected ? Theme.accent : Theme.text, for: .normal)
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        background.frame = bounds.insetBy(dx: 3, dy: 3)
        scroll.frame = background.bounds
        let h = scroll.bounds.height / visibleRows
        for (i, b) in buttons.enumerated() {
            b.frame = CGRect(x: 0, y: CGFloat(i) * h, width: scroll.bounds.width, height: h)
        }
        scroll.contentSize = CGSize(width: scroll.bounds.width, height: h * CGFloat(buttons.count))
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        background.backgroundColor = Theme.specialKey
    }
}

/// 自动换行的按钮网格：展开的候选词面板 / 符号面板。
final class FlowGridView: UIView {
    var onTap: ((Int) -> Void)?
    var columns = 6
    var rowHeight: CGFloat = 46
    var fontSize: CGFloat = 20

    private let scroll = UIScrollView()
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.delaysContentTouches = false
        scroll.alwaysBounceVertical = true
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(items: [String]) {
        buttons.forEach { $0.removeFromSuperview() }
        buttons = items.enumerated().map { (i, title) -> UIButton in
            let b = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in self?.onTap?(i) })
            b.setTitle(title, for: .normal)
            b.setTitleColor(Theme.text, for: .normal)
            b.setTitleColor(Theme.secondaryText, for: .highlighted)
            b.titleLabel?.font = .systemFont(ofSize: fontSize)
            b.backgroundColor = Theme.key
            b.layer.cornerRadius = 6
            scroll.addSubview(b)
            return b
        }
        scroll.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        let unit = bounds.width / CGFloat(columns)
        var x: CGFloat = 0
        var y: CGFloat = 0
        for b in buttons {
            let textWidth = b.intrinsicContentSize.width + 16
            let span = min(CGFloat(columns), max(1, (textWidth / unit).rounded(.up)))
            let w = span * unit
            if x + w > bounds.width + 0.5 {
                x = 0
                y += rowHeight
            }
            b.frame = CGRect(x: x, y: y, width: w, height: rowHeight).insetBy(dx: 3, dy: 3)
            x += w
        }
        scroll.contentSize = CGSize(width: bounds.width, height: y + rowHeight)
    }
}

/// 顶部候选栏：上方显示拼音，下方横向滚动的候选词，右侧展开按钮。
final class CandidateBar: UIView {
    var onSelect: ((Int) -> Void)?
    var onToggleExpand: (() -> Void)?

    var isExpanded = false {
        didSet {
            toggle.setImage(UIImage(systemName: isExpanded ? "chevron.up" : "chevron.down"), for: .normal)
        }
    }

    private let preeditLabel = UILabel()
    private let scroll = UIScrollView()
    private lazy var toggle = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
        self?.onToggleExpand?()
    })
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        preeditLabel.font = .systemFont(ofSize: 13)
        preeditLabel.textColor = Theme.text
        addSubview(preeditLabel)
        scroll.showsHorizontalScrollIndicator = false
        scroll.delaysContentTouches = false
        addSubview(scroll)
        toggle.tintColor = Theme.text
        toggle.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        addSubview(toggle)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(preedit: String, candidates: [String]) {
        preeditLabel.text = preedit
        buttons.forEach { $0.removeFromSuperview() }
        buttons = candidates.prefix(40).enumerated().map { (i, word) -> UIButton in
            let b = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in self?.onSelect?(i) })
            b.setTitle(word, for: .normal)
            b.setTitleColor(i == 0 ? Theme.accent : Theme.text, for: .normal)
            b.setTitleColor(Theme.secondaryText, for: .highlighted)
            b.titleLabel?.font = .systemFont(ofSize: 19, weight: i == 0 ? .semibold : .regular)
            scroll.addSubview(b)
            return b
        }
        toggle.isHidden = candidates.isEmpty
        scroll.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let top: CGFloat = 18
        preeditLabel.frame = CGRect(x: 10, y: 2, width: bounds.width - 20, height: top - 2)
        toggle.frame = CGRect(x: bounds.width - 44, y: top, width: 44, height: bounds.height - top)
        scroll.frame = CGRect(x: 0, y: top, width: bounds.width - 44, height: bounds.height - top)
        var x: CGFloat = 4
        for b in buttons {
            let w = max(40, b.intrinsicContentSize.width + 22)
            b.frame = CGRect(x: x, y: 0, width: w, height: scroll.bounds.height)
            x += w
        }
        scroll.contentSize = CGSize(width: x + 4, height: scroll.bounds.height)
    }
}
