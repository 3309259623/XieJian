// KeyboardView.swift
// 写简键盘 — 键盘本体视图（UIKit）
// 结构（自上而下）：候选栏（CandidateBarView，40pt）→ 字母区 / 数字符号页
// （SymbolsView，二者切换显示）→ 底行（123 / 😀 / 空格 / ⏎）→ 窄条
// （左下角 🌐 切换键盘，右下角 🎙 麦克风）。
// 本视图只负责排键、主题和把按键事件转发给 KeyboardViewController；
// 不持有引擎、不读写设置、不直接碰 textDocumentProxy。

import UIKit

/// 大小写状态：小写 → 大写（敲一个字母后回落小写）→ 大写锁定 → 小写，循环。
enum ShiftState {
    case lower
    case upper
    case locked
}

protocol KeyboardViewDelegate: AnyObject {
    /// 任意按键按下（touchDown）时调一次，供控制器播放按键音 / 震动。
    func keyboardViewDidPressAnyKey(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, didTapLetter letter: String)
    func keyboardView(_ view: KeyboardView, didTapPunctuation punct: String)
    func keyboardViewDidTapSpace(_ view: KeyboardView)
    func keyboardViewDidTapReturn(_ view: KeyboardView)
    func keyboardViewDidTapShift(_ view: KeyboardView)
    func keyboardViewDidTapNumbersToggle(_ view: KeyboardView)
    func keyboardViewDidTapEmojiButton(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, didSelectEmoji emoji: String)
    func keyboardViewDidTapGlobe(_ view: KeyboardView)
    func keyboardViewDidTapMicrophone(_ view: KeyboardView)
    /// 退格按下（长按计时从这里开始）。
    func keyboardViewBackspaceTouchDown(_ view: KeyboardView)
    /// 退格松开 / 滑出 / 取消（长按计时到这里结束）。
    func keyboardViewBackspaceTouchUp(_ view: KeyboardView)
    /// 退格一次短按（控制器据长按是否已触发决定是否再删一个）。
    func keyboardViewDidTapBackspace(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, didTapSymbol symbol: String)
    func keyboardViewDidTapSymbolsABC(_ view: KeyboardView)
}

final class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?

    // MARK: 子视图（控制器直接访问候选栏）

    let candidateBarView = CandidateBarView()
    let symbolsView = SymbolsView()

    private var theme: KeyboardTheme = .dark
    private var shiftState: ShiftState = .lower

    private var allKeyButtons: [KeyButton] = []
    private var letterButtons: [String: KeyButton] = [:]
    private var shiftButton: KeyButton!
    private var numbersButton: KeyButton!
    private var bottomReturnButton: KeyButton!
    private var micButton: KeyButton!
    private var spacePinLabel: UILabel!

    private let lettersStackView = UIStackView()
    private let emojiOverlayView = UIView()
    private let emojiCardView = UIView()

    var isShowingSymbols: Bool { !symbolsView.isHidden }
    var isEmojiPanelVisible: Bool { !emojiOverlayView.isHidden }

    private let emojis = ["😀", "😂", "❤️", "👍", "😭", "🙏", "😊", "🎉",
                          "👏", "😅", "😍", "🤣", "😘", "🥰", "😎", "🤔",
                          "😢", "😡", "👌", "🙌"]

    // MARK: 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        symbolsView.delegate = self
        buildLayout()
        buildEmojiPanel()
        applyTheme(.dark)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 布局

    private func buildLayout() {
        candidateBarView.translatesAutoresizingMaskIntoConstraints = false

        // 内容区：字母区与符号页叠在一起，切换时只改 isHidden。
        let contentView = UIView()
        contentView.translatesAutoresizingMaskIntoConstraints = false

        lettersStackView.axis = .vertical
        lettersStackView.spacing = 6
        lettersStackView.distribution = .fillEqually
        lettersStackView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(lettersStackView)
        symbolsView.translatesAutoresizingMaskIntoConstraints = false
        symbolsView.isHidden = true
        contentView.addSubview(symbolsView)
        NSLayoutConstraint.activate([
            lettersStackView.topAnchor.constraint(equalTo: contentView.topAnchor),
            lettersStackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            lettersStackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            lettersStackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            symbolsView.topAnchor.constraint(equalTo: contentView.topAnchor),
            symbolsView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            symbolsView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            symbolsView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
        lettersStackView.addArrangedSubview(makeRow1())
        lettersStackView.addArrangedSubview(makeRow2())
        lettersStackView.addArrangedSubview(makeRow3())
        lettersStackView.addArrangedSubview(makeBottomRow())

        // 底部窄条：左下角 🌐，右下角 🎙。
        let globeButton = makeKey(title: "🌐", kind: .function, actionID: "globe",
                                  keyValue: "🌐", showsPreview: false)
        globeButton.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
        globeButton.widthAnchor.constraint(equalToConstant: 48).isActive = true
        let micButton = makeKey(title: "🎙", kind: .function, actionID: "mic",
                                keyValue: "🎙", showsPreview: false)
        micButton.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
        micButton.widthAnchor.constraint(equalToConstant: 48).isActive = true
        self.micButton = micButton
        setMicrophoneEnabled(false) // 第一版语音未做：灰色图标，点一下只弹提示。
        let spacer = UIView()
        let stripStack = UIStackView(arrangedSubviews: [globeButton, spacer, micButton])
        stripStack.axis = .horizontal
        stripStack.spacing = 6
        stripStack.translatesAutoresizingMaskIntoConstraints = false

        let mainStack = UIStackView(arrangedSubviews: [candidateBarView, contentView, stripStack])
        mainStack.axis = .vertical
        mainStack.spacing = 6
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mainStack)
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            candidateBarView.heightAnchor.constraint(equalToConstant: 40),
            stripStack.heightAnchor.constraint(equalToConstant: 30),
        ])
    }

    // 第 1 行：Q W E R T Y U I O P + ⌫（⌫ 为 1.5 倍宽）。
    private func makeRow1() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill
        var anchor: KeyButton?
        for letter in ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"] {
            let button = makeLetterButton(letter: letter)
            if anchor == nil { anchor = button }
            row.addArrangedSubview(button)
        }
        let backspace = makeKey(title: "⌫", kind: .function, actionID: "backspace",
                                keyValue: "⌫", showsPreview: false)
        row.addArrangedSubview(backspace)
        if let anchor {
            backspace.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
        }
        return row
    }

    // 第 2 行：A S D F G H J K L + ⏎（⏎ 为 1.5 倍宽），左右各缩进 12pt。
    private func makeRow2() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        var anchor: KeyButton?
        for letter in ["A", "S", "D", "F", "G", "H", "J", "K", "L"] {
            let button = makeLetterButton(letter: letter)
            if anchor == nil { anchor = button }
            row.addArrangedSubview(button)
        }
        let returnButton = makeKey(title: "⏎", kind: .function, actionID: "return",
                                   keyValue: "⏎", showsPreview: false)
        row.addArrangedSubview(returnButton)
        if let anchor {
            returnButton.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
        }
        return row
    }

    // 第 3 行：⇧ + Z X C V B N M + ， 。 ？（⇧ 为 1.5 倍宽）。
    private func makeRow3() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill
        let shift = makeKey(title: "⇧", kind: .function, actionID: "shift",
                            keyValue: "⇧", showsPreview: false)
        shiftButton = shift
        row.addArrangedSubview(shift)
        var anchor: KeyButton?
        for letter in ["Z", "X", "C", "V", "B", "N", "M"] {
            let button = makeLetterButton(letter: letter)
            if anchor == nil { anchor = button }
            row.addArrangedSubview(button)
        }
        for punct in ["，", "。", "？"] {
            let button = makeKey(title: punct, kind: .letter, actionID: "punct",
                                 keyValue: punct, showsPreview: true)
            row.addArrangedSubview(button)
        }
        if let anchor {
            shift.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
        }
        return row
    }

    // 底行：123，😀，空格（最宽），⏎/发送。
    private func makeBottomRow() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill

        let numbers = makeKey(title: "123", kind: .function, actionID: "numbers",
                              keyValue: "123", showsPreview: false)
        numbersButton = numbers
        row.addArrangedSubview(numbers)

        let emoji = makeKey(title: "😀", kind: .function, actionID: "emoji",
                            keyValue: "😀", showsPreview: false)
        emoji.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
        row.addArrangedSubview(emoji)

        let space = makeKey(title: "空格", kind: .space, actionID: "space",
                            keyValue: " ", showsPreview: false)
        row.addArrangedSubview(space)
        // 空格键右下角的小“拼”字。
        let pinLabel = UILabel()
        pinLabel.text = "拼"
        pinLabel.font = UIFont.systemFont(ofSize: 9, weight: .regular)
        pinLabel.translatesAutoresizingMaskIntoConstraints = false
        space.addSubview(pinLabel)
        NSLayoutConstraint.activate([
            pinLabel.trailingAnchor.constraint(equalTo: space.trailingAnchor, constant: -4),
            pinLabel.bottomAnchor.constraint(equalTo: space.bottomAnchor, constant: -2),
        ])
        spacePinLabel = pinLabel

        let returnButton = makeKey(title: "换行", kind: .function, actionID: "return",
                                   keyValue: "⏎", showsPreview: false)
        bottomReturnButton = returnButton
        row.addArrangedSubview(returnButton)

        // 宽度比：123 : 😀 : 空格 : ⏎ = 1 : 1 : 4 : 1.8。
        emoji.widthAnchor.constraint(equalTo: numbers.widthAnchor).isActive = true
        space.widthAnchor.constraint(equalTo: numbers.widthAnchor, multiplier: 4).isActive = true
        returnButton.widthAnchor.constraint(equalTo: numbers.widthAnchor, multiplier: 1.8).isActive = true
        return row
    }

    private func makeLetterButton(letter: String) -> KeyButton {
        let button = makeKey(title: letter, kind: .letter, actionID: "letter",
                             keyValue: letter.lowercased(), showsPreview: true)
        letterButtons[letter.lowercased()] = button
        return button
    }

    private func makeKey(title: String, kind: KeyButton.Kind, actionID: String,
                         keyValue: String, showsPreview: Bool) -> KeyButton {
        let button = KeyButton()
        button.configure(title: title, kind: kind, theme: theme,
                         actionID: actionID, keyValue: keyValue, showsPreview: showsPreview)
        button.addTarget(self, action: #selector(keyTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(keyTouchUpInside(_:)), for: .touchUpInside)
        button.addTarget(self, action: #selector(keyTouchCancelled(_:)),
                         for: [.touchUpOutside, .touchCancel, .touchDragExit])
        allKeyButtons.append(button)
        return button
    }

    // MARK: 表情面板（约 20 个常用表情，点一个直接上屏）

    private func buildEmojiPanel() {
        emojiOverlayView.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        emojiOverlayView.isHidden = true
        emojiOverlayView.translatesAutoresizingMaskIntoConstraints = false

        // 遮罩用一个透明按钮（不用 UITapGestureRecognizer：手势会抢卡片内
        // 表情按钮的触摸；按钮放在卡片下层，点卡片外的区域才收起）。
        let dismissButton = UIButton(type: .custom)
        dismissButton.addTarget(self, action: #selector(emojiOverlayDismissTapped), for: .touchUpInside)
        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        emojiOverlayView.addSubview(dismissButton)

        emojiCardView.layer.cornerRadius = 12
        emojiCardView.translatesAutoresizingMaskIntoConstraints = false
        emojiOverlayView.addSubview(emojiCardView)

        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 4
        grid.distribution = .fillEqually
        grid.translatesAutoresizingMaskIntoConstraints = false
        emojiCardView.addSubview(grid)
        for rowIndex in 0..<4 {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 4
            row.distribution = .fillEqually
            for colIndex in 0..<5 {
                let emoji = emojis[rowIndex * 5 + colIndex]
                let button = UIButton(type: .system)
                button.setTitle(emoji, for: .normal)
                button.titleLabel?.font = UIFont.systemFont(ofSize: 28, weight: .regular)
                button.addTarget(self, action: #selector(emojiTapped(_:)), for: .touchUpInside)
                row.addArrangedSubview(button)
            }
            grid.addArrangedSubview(row)
        }

        // 表情面板盖在内容区（字母区 + 符号页）之上：直接加到 KeyboardView
        // 自身上（而不是 contentView 里），面板区域超出 contentView 时
        // 触摸仍能正常命中。
        addSubview(emojiOverlayView)
        NSLayoutConstraint.activate([
            emojiOverlayView.topAnchor.constraint(equalTo: candidateBarView.bottomAnchor, constant: 6),
            emojiOverlayView.leadingAnchor.constraint(equalTo: leadingAnchor),
            emojiOverlayView.trailingAnchor.constraint(equalTo: trailingAnchor),
            emojiOverlayView.bottomAnchor.constraint(equalTo: bottomAnchor),
            dismissButton.topAnchor.constraint(equalTo: emojiOverlayView.topAnchor),
            dismissButton.leadingAnchor.constraint(equalTo: emojiOverlayView.leadingAnchor),
            dismissButton.trailingAnchor.constraint(equalTo: emojiOverlayView.trailingAnchor),
            dismissButton.bottomAnchor.constraint(equalTo: emojiOverlayView.bottomAnchor),
            emojiCardView.centerXAnchor.constraint(equalTo: emojiOverlayView.centerXAnchor),
            emojiCardView.centerYAnchor.constraint(equalTo: emojiOverlayView.centerYAnchor),
            emojiCardView.widthAnchor.constraint(lessThanOrEqualTo: emojiOverlayView.widthAnchor, constant: -32),
            grid.topAnchor.constraint(equalTo: emojiCardView.topAnchor, constant: 10),
            grid.leadingAnchor.constraint(equalTo: emojiCardView.leadingAnchor, constant: 10),
            grid.trailingAnchor.constraint(equalTo: emojiCardView.trailingAnchor, constant: -10),
            grid.bottomAnchor.constraint(equalTo: emojiCardView.bottomAnchor, constant: -10),
        ])
    }

    func showEmojiPanel() {
        emojiOverlayView.isHidden = false
    }

    func hideEmojiPanel() {
        emojiOverlayView.isHidden = true
    }

    // MARK: 状态更新（由控制器调用）

    func setShiftState(_ state: ShiftState) {
        shiftState = state
        let uppercase = state != .lower
        for (letter, button) in letterButtons {
            button.updateTitle(uppercase ? letter.uppercased() : letter)
        }
        switch state {
        case .lower:
            shiftButton.updateTitle("⇧")
            shiftButton.usesLockedAppearance = false
        case .upper:
            shiftButton.updateTitle("⇪")
            shiftButton.usesLockedAppearance = false
        case .locked:
            shiftButton.updateTitle("⇪")
            shiftButton.usesLockedAppearance = true
        }
    }

    func showSymbols(_ show: Bool) {
        symbolsView.isHidden = !show
        lettersStackView.isHidden = show
        numbersButton.updateTitle(show ? "ABC" : "123")
        if show { hideEmojiPanel() }
    }

    /// 发送键文案按 returnKeyType 自适应（发送 / 搜索 / 前往 / 换行等）。
    func updateReturnKeyTitle(_ title: String) {
        bottomReturnButton.updateTitle(title)
    }

    /// 麦克风是否可用。第一版语音未做，始终传 false：图标灰色。
    /// 第二阶段赋上真正的语音启动闭包后，控制器传 true 恢复正常颜色。
    func setMicrophoneEnabled(_ enabled: Bool) {
        micButton.alpha = enabled ? 1.0 : 0.55
    }

    func applyTheme(_ theme: KeyboardTheme) {
        self.theme = theme
        backgroundColor = theme.keyboardBackground
        candidateBarView.applyTheme(theme)
        symbolsView.applyTheme(theme)
        symbolsView.onKeyPressFeedback = { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.delegate?.keyboardViewDidPressAnyKey(strongSelf)
        }
        for button in allKeyButtons {
            button.applyTheme(theme)
        }
        spacePinLabel.textColor = theme.secondaryTextColor
        emojiCardView.backgroundColor = theme.functionKeyBackground
    }

    // MARK: 按键事件

    @objc private func keyTouchDown(_ sender: KeyButton) {
        delegate?.keyboardViewDidPressAnyKey(self)
        if sender.actionID == "backspace" {
            delegate?.keyboardViewBackspaceTouchDown(self)
        }
    }

    @objc private func keyTouchUpInside(_ sender: KeyButton) {
        switch sender.actionID {
        case "letter":
            delegate?.keyboardView(self, didTapLetter: sender.keyValue)
        case "punct":
            delegate?.keyboardView(self, didTapPunctuation: sender.keyValue)
        case "space":
            delegate?.keyboardViewDidTapSpace(self)
        case "return":
            delegate?.keyboardViewDidTapReturn(self)
        case "shift":
            delegate?.keyboardViewDidTapShift(self)
        case "numbers":
            delegate?.keyboardViewDidTapNumbersToggle(self)
        case "emoji":
            delegate?.keyboardViewDidTapEmojiButton(self)
        case "globe":
            delegate?.keyboardViewDidTapGlobe(self)
        case "mic":
            delegate?.keyboardViewDidTapMicrophone(self)
        case "backspace":
            delegate?.keyboardViewDidTapBackspace(self)
            delegate?.keyboardViewBackspaceTouchUp(self)
        default:
            break
        }
    }

    @objc private func keyTouchCancelled(_ sender: KeyButton) {
        if sender.actionID == "backspace" {
            delegate?.keyboardViewBackspaceTouchUp(self)
        }
    }

    @objc private func emojiTapped(_ sender: UIButton) {
        guard let emoji = sender.title(for: .normal) else { return }
        hideEmojiPanel()
        delegate?.keyboardView(self, didSelectEmoji: emoji)
    }

    @objc private func emojiOverlayDismissTapped() {
        hideEmojiPanel()
    }
}

// MARK: - SymbolsViewDelegate（符号页事件原样转发给控制器）

extension KeyboardView: SymbolsViewDelegate {
    func symbolsView(_ view: SymbolsView, didTapSymbol symbol: String) {
        delegate?.keyboardView(self, didTapSymbol: symbol)
    }

    func symbolsViewDidTapABC(_ view: SymbolsView) {
        delegate?.keyboardViewDidTapSymbolsABC(self)
    }

    func symbolsViewDidTapDelete(_ view: SymbolsView) {
        // 符号页退格只做单次删除，不做长按连续删。
        delegate?.keyboardViewDidTapBackspace(self)
    }
}
