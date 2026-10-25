import UIKit
import T9Core

final class KeyboardViewController: UIInputViewController {
    /// 键盘扩展进程可能在多次弹出键盘之间保留，词库只加载一次
    private static var sharedLexicon: Lexicon?

    private let keyboardView = KeyboardView()
    private var composer: Composer?
    private var heightConstraint: NSLayoutConstraint?
    private var loading = true

    private lazy var globeButton: UIButton = {
        let b = UIButton(type: .system)
        b.setTitle("🌐", for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 18)
        b.backgroundColor = Theme.specialKey
        b.layer.cornerRadius = 6
        b.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        return b
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        keyboardView.delegate = self
        view.addSubview(keyboardView)
        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        loadLexicon()
        refresh()
    }

    override func viewWillLayoutSubviews() {
        keyboardView.showsGlobeKey = needsInputModeSwitchKey
        updateHeight()
        super.viewWillLayoutSubviews()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        refresh()
    }

    private func updateHeight() {
        let screen = view.window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let landscape = screen.width > screen.height
        let height = KeyboardView.barHeight + (landscape ? 168 : 216)
        if let c = heightConstraint {
            c.constant = height
        } else {
            let c = view.heightAnchor.constraint(equalToConstant: height)
            c.priority = UILayoutPriority(999)
            c.isActive = true
            heightConstraint = c
        }
    }

    private func loadLexicon() {
        if let lex = Self.sharedLexicon {
            setUp(lex)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let lex = try? Lexicon.bundled()
            DispatchQueue.main.async { [weak self] in
                guard let lex else { return }
                Self.sharedLexicon = lex
                self?.setUp(lex)
            }
        }
    }

    private func setUp(_ lexicon: Lexicon) {
        let defaults = UserDefaults.standard
        let saved = defaults.dictionary(forKey: "history") as? [String: Int] ?? [:]
        let history = UserHistory(counts: saved) { counts in
            defaults.set(counts, forKey: "history")
        }
        composer = Composer(lexicon: lexicon, history: history)
        loading = false
        refresh()
    }

    private func refresh() {
        var state = KeyboardState()
        state.returnTitle = returnTitle()
        if loading {
            state.preedit = "词库加载中…"
        } else if let c = composer {
            state.isComposing = c.isComposing
            state.preedit = c.preeditText
            state.candidates = c.candidates.map(\.word)
            state.pinyinOptions = c.pinyinOptions
            state.selectedOption = c.syllableFilter.flatMap { c.pinyinOptions.firstIndex(of: $0) }
        }
        keyboardView.render(state)
    }

    private func returnTitle() -> String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .search, .google, .yahoo: return "搜索"
        case .send: return "发送"
        case .go, .route, .join: return "前往"
        case .done: return "完成"
        case .next: return "下一项"
        default: return "换行"
        }
    }

    /// 有输入时先上屏首选词（例如输入中直接点标点）
    private func commitTopCandidate() {
        guard let c = composer, c.isComposing else { return }
        if let top = c.candidates.first {
            textDocumentProxy.insertText(c.select(top))
        }
        if c.isComposing {
            textDocumentProxy.insertText(c.rawText)
            c.reset()
        }
    }
}

extension KeyboardViewController: KeyboardViewDelegate {
    func keyboardViewGlobeButton(_ view: KeyboardView) -> UIButton? {
        globeButton
    }

    func keyboardView(_ view: KeyboardView, perform action: KeyAction) {
        let proxy = textDocumentProxy
        guard let composer else {
            // 词库还没加载好时只处理与组字无关的按键
            switch action {
            case .delete: proxy.deleteBackward()
            case .space: proxy.insertText(" ")
            case .newline: proxy.insertText("\n")
            case let .insert(s): proxy.insertText(s)
            default: break
            }
            return
        }

        switch action {
        case let .letter(d):
            composer.appendKey(d)
        case let .glide(path):
            composer.appendGlide(path)
        case .separator:
            if composer.isComposing {
                composer.appendSeparator()
            }
        case .delete:
            if composer.isComposing {
                composer.deleteLast()
            } else {
                proxy.deleteBackward()
            }
        case .clear:
            composer.reset()
        case .space:
            if composer.isComposing, let top = composer.candidates.first {
                proxy.insertText(composer.select(top))
            } else if !composer.isComposing {
                proxy.insertText(" ")
            }
        case .newline:
            if composer.isComposing {
                proxy.insertText(composer.rawText)
                composer.reset()
            } else {
                proxy.insertText("\n")
            }
        case let .insert(s):
            commitTopCandidate()
            proxy.insertText(s)
        case let .candidate(i):
            guard i < composer.candidates.count else { break }
            proxy.insertText(composer.select(composer.candidates[i]))
        case let .pinyinOption(i):
            guard i < composer.pinyinOptions.count else { break }
            let option = composer.pinyinOptions[i]
            composer.setSyllableFilter(composer.syllableFilter == option ? nil : option)
        }
        refresh()
    }
}
