import UIKit
import T9Core

enum KeyAction {
    case letter(UInt8)
    case glide([GridPoint])
    case separator
    case delete
    case clear
    case space
    case newline
    case insert(String)
    case candidate(Int)
    case pinyinOption(Int)
}

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, perform action: KeyAction)
    func keyboardViewGlobeButton(_ view: KeyboardView) -> UIButton?
}

struct KeyboardState {
    var preedit = ""
    var candidates: [String] = []
    var pinyinOptions: [String] = []
    var selectedOption: Int?
    var isComposing = false
    var returnTitle = "换行"
}

/// 整个键盘：候选栏 + 按键区。按键区是 5 列 × 4 行的网格，中间 3 列前 3 行就是九宫格。
final class KeyboardView: UIView, UIInputViewAudioFeedback {
    enum Page { case chinese, numbers, symbols }

    weak var delegate: KeyboardViewDelegate?
    var showsGlobeKey = false {
        didSet { if showsGlobeKey != oldValue { rebuildKeys() } }
    }

    var enableInputClicksWhenVisible: Bool { true }

    static let punctuation = ["，", "。", "？", "！", "、", "：", "；", "…", "～", "“", "”", "（", "）"]
    static let numberSymbols = ["+", "-", "*", "/", "=", "%", ".", "@", "#", ":", ",", "(", ")"]
    static let symbols = [
        "，", "。", "？", "！", "、", "：", "；", "…", "～", "·", "“", "”", "‘", "’",
        "（", "）", "《", "》", "【", "】", "「", "」", "—", "￥",
        ",", ".", "?", "!", ":", ";", "'", "\"", "(", ")", "[", "]", "{", "}", "<", ">",
        "@", "#", "$", "%", "^", "&", "*", "-", "_", "+", "=", "/", "\\", "|", "~", "`",
        "😀", "😂", "🥲", "😊", "👍", "🙏", "❤️", "🎉",
    ]

    private(set) var page: Page = .chinese
    private var state = KeyboardState()
    private var isExpanded = false

    private let candidateBar = CandidateBar()
    private let keyArea = KeyAreaView()
    private let leftColumn = ListColumnView()
    private let expandedGrid = FlowGridView()
    private let symbolGrid = FlowGridView()

    static let barHeight: CGFloat = 58

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.background
        addSubview(candidateBar)
        addSubview(keyArea)
        addSubview(leftColumn)
        addSubview(symbolGrid)
        addSubview(expandedGrid)
        expandedGrid.isHidden = true
        expandedGrid.backgroundColor = Theme.background
        symbolGrid.isHidden = true

        candidateBar.onSelect = { [weak self] i in self?.send(.candidate(i)) }
        candidateBar.onToggleExpand = { [weak self] in self?.setExpanded(!(self?.isExpanded ?? true)) }
        expandedGrid.onTap = { [weak self] i in
            self?.setExpanded(false)
            self?.send(.candidate(i))
        }
        symbolGrid.columns = 7
        symbolGrid.onTap = { [weak self] i in self?.send(.insert(Self.symbols[i])) }
        symbolGrid.set(items: Self.symbols)
        leftColumn.onTap = { [weak self] i in self?.leftColumnTapped(i) }
        keyArea.onKey = { [weak self] kind in self?.keyTapped(kind) }
        keyArea.onGlide = { [weak self] path in self?.send(.glide(path)) }
        keyArea.onDeleteRepeat = { [weak self] in self?.send(.delete) }
        rebuildKeys()
    }

    required init?(coder: NSCoder) { fatalError() }

    func render(_ newState: KeyboardState) {
        state = newState
        candidateBar.update(preedit: state.preedit, candidates: state.candidates)
        if !state.isComposing || state.candidates.isEmpty {
            setExpanded(false)
        } else if isExpanded {
            expandedGrid.set(items: Array(state.candidates))
        }
        updateLeftColumn()
        keyArea.setTitle(state.isComposing ? "选定" : "空格", for: .space)
        keyArea.setTitle(state.isComposing ? "确定" : state.returnTitle, for: .returnKey)
    }

    private func send(_ action: KeyAction) {
        UIDevice.current.playInputClick()
        delegate?.keyboardView(self, perform: action)
    }

    private func setExpanded(_ expanded: Bool) {
        guard expanded != isExpanded else { return }
        isExpanded = expanded
        candidateBar.isExpanded = expanded
        expandedGrid.isHidden = !expanded
        if expanded {
            expandedGrid.set(items: state.candidates)
        }
    }

    private func setPage(_ newPage: Page) {
        page = newPage
        setExpanded(false)
        rebuildKeys()
    }

    private func keyTapped(_ kind: KeyCap.Kind) {
        switch kind {
        case let .letter(d): send(.letter(d))
        case .separator: send(.separator)
        case .delete: send(.delete)
        case .clear: send(.clear)
        case .returnKey: send(.newline)
        case .space: send(.space)
        case .symbols: setPage(.symbols)
        case .numbers: setPage(.numbers)
        case .back: setPage(.chinese)
        case .globe: break
        case let .insert(s): send(.insert(s))
        }
    }

    private func leftColumnTapped(_ i: Int) {
        switch page {
        case .chinese:
            if state.isComposing && !state.pinyinOptions.isEmpty {
                send(.pinyinOption(i))
            } else {
                send(.insert(Self.punctuation[i]))
            }
        case .numbers:
            send(.insert(Self.numberSymbols[i]))
        case .symbols:
            break
        }
    }

    private func updateLeftColumn() {
        switch page {
        case .chinese:
            if state.isComposing && !state.pinyinOptions.isEmpty {
                leftColumn.set(items: state.pinyinOptions, selected: state.selectedOption)
            } else {
                leftColumn.set(items: Self.punctuation, selected: nil)
            }
        case .numbers:
            leftColumn.set(items: Self.numberSymbols, selected: nil)
        case .symbols:
            break
        }
        leftColumn.isHidden = page == .symbols
        symbolGrid.isHidden = page != .symbols
    }

    private func rebuildKeys() {
        var keys: [KeyCap] = []
        func key(_ kind: KeyCap.Kind, _ title: String, sub: String? = nil, special: Bool = false,
                 _ col: Int, _ row: Int, colSpan: Int = 1, rowSpan: Int = 1) {
            keys.append(KeyCap(kind: kind, title: title, subtitle: sub, special: special,
                               col: col, row: row, colSpan: colSpan, rowSpan: rowSpan))
        }

        switch page {
        case .chinese:
            key(.separator, "分词", sub: "1", 1, 0)
            for d in Keypad.letterKeys {
                let i = Int(d) - 49
                key(.letter(d), Keypad.labels[d] ?? "", sub: String(Character(UnicodeScalar(d))), 1 + i % 3, i / 3)
            }
            key(.delete, "⌫", special: true, 4, 0)
            key(.clear, "重输", special: true, 4, 1)
            key(.returnKey, state.returnTitle, special: true, 4, 2, rowSpan: 2)
            if showsGlobeKey {
                key(.globe, "🌐", special: true, 0, 3)
            } else {
                key(.symbols, "符", special: true, 0, 3)
            }
            key(.numbers, "123", special: true, 1, 3)
            key(.space, "空格", 2, 3, colSpan: 2)
        case .numbers:
            for n in 1...9 {
                key(.insert(String(n)), String(n), 1 + (n - 1) % 3, (n - 1) / 3)
            }
            key(.delete, "⌫", special: true, 4, 0)
            key(.insert("."), ".", special: true, 4, 1)
            key(.returnKey, state.returnTitle, special: true, 4, 2, rowSpan: 2)
            key(.back, "返回", special: true, 0, 3)
            key(.symbols, "符", special: true, 1, 3)
            key(.insert("0"), "0", 2, 3)
            key(.space, "空格", 3, 3)
        case .symbols:
            key(.back, "返回", special: true, 0, 3)
            key(.space, "空格", 1, 3, colSpan: 3)
            key(.delete, "⌫", special: true, 4, 3)
        }

        keyArea.setKeys(keys, glideEnabled: page == .chinese)
        if showsGlobeKey, page == .chinese, let globe = delegate?.keyboardViewGlobeButton(self) {
            keyArea.attachGlobe(globe)
        } else {
            keyArea.attachGlobe(nil)
        }
        updateLeftColumn()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let barH = Self.barHeight
        candidateBar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barH)
        let area = CGRect(x: 0, y: barH, width: bounds.width, height: bounds.height - barH)
        keyArea.frame = area
        expandedGrid.frame = area.insetBy(dx: 3, dy: 3)
        expandedGrid.rowHeight = max(40, area.height / 5)
        let cols = keyArea.columnFrames()
        let rowH = area.height / 4
        leftColumn.frame = CGRect(x: cols[0].minX, y: area.minY, width: cols[0].width, height: rowH * 3)
        symbolGrid.frame = CGRect(x: 3, y: area.minY + 3, width: area.width - 6, height: rowH * 3 - 6)
        symbolGrid.rowHeight = rowH
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        backgroundColor = Theme.background
    }
}

/// 按键区：负责点击和滑行的识别，以及滑行轨迹的绘制。
final class KeyAreaView: UIView {
    var onKey: ((KeyCap.Kind) -> Void)?
    var onGlide: (([GridPoint]) -> Void)?
    var onDeleteRepeat: (() -> Void)?

    private var keys: [KeyCap] = []
    private var glideEnabled = true
    private weak var globe: UIButton?
    private let trail = CAShapeLayer()

    private final class Track {
        let key: KeyCap?
        var points: [CGPoint]
        var gliding = false
        /// 另一根手指按下时，未结束的点击会被提前确认，避免两指快速输入时顺序错乱
        var committed = false

        init(key: KeyCap?, point: CGPoint) {
            self.key = key
            self.points = [point]
        }
    }

    private var tracks: [ObjectIdentifier: Track] = [:]
    private var repeatTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        trail.strokeColor = Theme.trail.cgColor
        trail.fillColor = nil
        trail.lineWidth = 7
        trail.lineCap = .round
        trail.lineJoin = .round
        layer.addSublayer(trail)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setKeys(_ newKeys: [KeyCap], glideEnabled: Bool) {
        cancelAllTracks()
        keys.forEach { $0.removeFromSuperview() }
        keys = newKeys
        self.glideEnabled = glideEnabled
        keys.forEach { addSubview($0) }
        trail.removeFromSuperlayer()
        layer.addSublayer(trail)
        setNeedsLayout()
    }

    func attachGlobe(_ button: UIButton?) {
        if globe !== button {
            globe?.removeFromSuperview()
        }
        globe = button
        if let button {
            addSubview(button)
        }
        setNeedsLayout()
    }

    func setTitle(_ title: String, for kind: KeyCap.Kind) {
        for k in keys {
            switch (k.kind, kind) {
            case (.space, .space), (.returnKey, .returnKey):
                k.titleLabel.text = title
            default:
                break
            }
        }
    }

    /// 5 列的位置：两侧功能列较窄，中间 3 列为九宫格。
    func columnFrames() -> [CGRect] {
        let side = (bounds.width * 0.18).rounded()
        let mid = (bounds.width - side * 2) / 3
        let xs: [CGFloat] = [0, side, side + mid, side + mid * 2, side + mid * 3]
        let ws: [CGFloat] = [side, mid, mid, mid, side]
        return zip(xs, ws).map { CGRect(x: $0, y: 0, width: $1, height: bounds.height) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let cols = columnFrames()
        let rowH = bounds.height / 4
        for k in keys {
            let c = k.cell
            let x0 = cols[c.col].minX
            let x1 = cols[c.col + c.colSpan - 1].maxX
            k.frame = CGRect(x: x0, y: CGFloat(c.row) * rowH, width: x1 - x0, height: rowH * CGFloat(c.rowSpan))
                .insetBy(dx: 3, dy: 4)
        }
        if let globe, let globeKey = keys.first(where: { if case .globe = $0.kind { return true }; return false }) {
            globe.frame = globeKey.frame
        }
        trail.frame = bounds
    }

    private func key(at p: CGPoint) -> KeyCap? {
        let cols = columnFrames()
        let rowH = bounds.height / 4
        // 按单元格判断而不是按键的可见区域，键与键之间的缝隙也能点中
        return keys.first { k in
            let c = k.cell
            let rect = CGRect(x: cols[c.col].minX, y: CGFloat(c.row) * rowH,
                              width: cols[c.col + c.colSpan - 1].maxX - cols[c.col].minX,
                              height: rowH * CGFloat(c.rowSpan))
            return rect.contains(p)
        }
    }

    /// 视图坐标 → 九宫格坐标（以键为单位，"1" 键左上角为原点）
    private func gridPoint(_ p: CGPoint) -> GridPoint {
        let cols = columnFrames()
        let rowH = bounds.height / 4
        return GridPoint(x: Double((p.x - cols[1].minX) / cols[1].width), y: Double(p.y / rowH))
    }

    // MARK: - 触摸

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            for other in tracks.values where !other.gliding && !other.committed {
                other.committed = true
                other.key?.isHighlighted = false
                if let k = other.key { commitTap(k) }
            }
            let p = t.location(in: self)
            let k = key(at: p)
            k?.isHighlighted = true
            tracks[ObjectIdentifier(t)] = Track(key: k, point: p)
            if let k, case .delete = k.kind {
                onKey?(.delete)
                startRepeat()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let track = tracks[ObjectIdentifier(t)] else { continue }
            let p = t.location(in: self)
            track.points.append(p)
            if !track.gliding, !track.committed, glideEnabled, let k = track.key, case .letter = k.kind,
               !tracks.values.contains(where: { $0.gliding }) {
                let slop = k.bounds.width * 0.2
                if !k.frame.insetBy(dx: -slop, dy: -slop).contains(p) {
                    track.gliding = true
                    k.isHighlighted = false
                }
            }
            if track.gliding {
                let path = UIBezierPath()
                path.move(to: track.points[0])
                track.points.dropFirst().forEach { path.addLine(to: $0) }
                trail.path = path.cgPath
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let track = tracks.removeValue(forKey: ObjectIdentifier(t)) else { continue }
            track.key?.isHighlighted = false
            if let k = track.key, case .delete = k.kind {
                stopRepeat()
                continue
            }
            if track.gliding {
                trail.path = nil
                onGlide?(track.points.map(gridPoint))
            } else if !track.committed, let k = track.key {
                commitTap(k)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            if let track = tracks.removeValue(forKey: ObjectIdentifier(t)) {
                track.key?.isHighlighted = false
                if track.gliding { trail.path = nil }
            }
        }
        stopRepeat()
    }

    private func commitTap(_ k: KeyCap) {
        if case .delete = k.kind { return }
        onKey?(k.kind)
    }

    private func cancelAllTracks() {
        tracks.values.forEach { $0.key?.isHighlighted = false }
        tracks.removeAll()
        trail.path = nil
        stopRepeat()
    }

    private func startRepeat() {
        stopRepeat()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in
                self?.onDeleteRepeat?()
            }
        }
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}
