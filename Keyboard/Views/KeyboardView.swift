// KeyboardView.swift
// 写简键盘 — 键盘本体视图（UIKit）
// 结构（自上而下）：候选栏（CandidateBarView，40pt）→ 字母区 / 数字符号页
// （SymbolsView，二者切换显示）。布局照原生键盘：
//   第 1 行 10 个字母，第 2 行 9 个字母（左右缩进），
//   第 3 行 ⇧ + 7 个字母 + ⌫，底行 123 / 😀 / 空格 / ⏎。
// 没有第 5 行：地球仪与麦克风由 iOS 26+ 键盘下方的系统底座提供，
// 键盘自己不再画一排（0.1.0 的黑底窄条与系统底座重复、格格不入）。
// 背景是液态玻璃：iOS 26+ 用 UIGlassEffect，低版本用系统材质；
// 按键用半透明动态色，随系统浅色/深色自适应。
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
    func keyboardViewDidTapSpace(_ view: KeyboardView)
    func keyboardViewDidTapReturn(_ view: KeyboardView)
    func keyboardViewDidTapShift(_ view: KeyboardView)
    func keyboardViewDidTapNumbersToggle(_ view: KeyboardView)
    func keyboardViewDidTapEmojiButton(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, didSelectEmoji emoji: String)
    /// 退格按下（长按计时从这里开始）。
    func keyboardViewBackspaceTouchDown(_ view: KeyboardView)
    /// 退格松开 / 滑出 / 取消（长按计时到这里结束）。
    func keyboardViewBackspaceTouchUp(_ view: KeyboardView)
    /// 退格一次短按（控制器据长按是否已触发决定是否再删一个）。
    func keyboardViewDidTapBackspace(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, didTapSymbol symbol: String)
    func keyboardViewDidTapSymbolsABC(_ view: KeyboardView)
    /// 首排字母键上滑输入数字（Q→1 … P→0），letter 为原字母，digit 为数字。
    func keyboardView(_ view: KeyboardView, didSwipeUpOnLetter letter: String, digit: String)
    /// 空格左侧常驻标点键（设置里开时才有）。
    func keyboardView(_ view: KeyboardView, didTapSpacePunct punct: String)
    /// 退格键左滑：清空待上屏的拼音串。
    func keyboardViewDidSwipeLeftOnBackspace(_ view: KeyboardView)
    /// 长按空格移光标（设置里开时才有）：按下开始、横滑移动、松开结束。
    func keyboardViewSpaceLongPressBegan(_ view: KeyboardView)
    func keyboardViewSpacePanChanged(_ view: KeyboardView, translationX: CGFloat)
    func keyboardViewSpaceLongPressEnded(_ view: KeyboardView)
}

final class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?

    // MARK: 子视图（控制器直接访问候选栏）

    let candidateBarView = CandidateBarView()
    let symbolsView = SymbolsView()

    private var theme: KeyboardTheme = .glass
    private var shiftState: ShiftState = .lower

    private var allKeyButtons: [KeyButton] = []
    private var letterButtons: [String: KeyButton] = [:]
    private var shiftButton: KeyButton!
    private var numbersButton: KeyButton!
    private var bottomReturnButton: KeyButton!
    private var spaceButton: KeyButton!
    private var backspaceButton: KeyButton!
    private var spacePinLabel: UILabel!
    private var bottomRow: UIStackView!
    /// 底行宽度约束（每次重建底行时先停用旧的，避免残留约束冲突）。
    private var bottomRowConstraints: [NSLayoutConstraint] = []

    /// 显示左下角表情键（设置）；关了隐藏表情键，空格自动加宽。
    private var showEmojiKey = true
    /// 空格左侧常驻标点键（设置）："off" / "，" / "。"。
    private var spacePunctKey = "off"
    private var swipeUpDigitsEnabled = false
    private var spaceCursorEnabled = false
    private var swipeUpRecognizers: [UISwipeGestureRecognizer] = []
    private var spaceLongPressRecognizer: UILongPressGestureRecognizer?
    private var spacePanRecognizer: UIPanGestureRecognizer?

    /// 首排字母键上滑出的数字（Q→1 … P→0）。
    private static let swipeUpDigits: [String: String] = [
        "Q": "1", "W": "2", "E": "3", "R": "4", "T": "5",
        "Y": "6", "U": "7", "I": "8", "O": "9", "P": "0",
    ]

    /// 液态玻璃背景（iOS 26+ 为 UIGlassEffect，低版本为系统材质）；
    /// 非玻璃主题时隐藏，背景色由主题提供。
    private let backgroundEffectView = KeyboardView.makeBackgroundEffectView()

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
        applyTheme(.glass)
        // 初始即小写：字母键创建时标题是大写，不调一次会一直显示大写
        // （0.1.0 真机上字母全是大写，与原生小写不一致）。
        setShiftState(.lower)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 布局

    private func buildLayout() {
        candidateBarView.translatesAutoresizingMaskIntoConstraints = false

        // 液态玻璃背景垫在最下层（只在玻璃主题时显示，见 applyTheme）。
        backgroundEffectView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backgroundEffectView)
        NSLayoutConstraint.activate([
            backgroundEffectView.topAnchor.constraint(equalTo: topAnchor),
            backgroundEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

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
        // 底行单独建一个栈，表情键 / 常驻标点键开关变了就重填内容（不重建整键盘）。
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.spacing = 5
        bottomRow.distribution = .fill
        self.bottomRow = bottomRow
        lettersStackView.addArrangedSubview(bottomRow)
        fillBottomRow()

        // 没有底部窄条：地球仪与麦克风在 iOS 26+ 系统底座里，不再自己画一排。

        let mainStack = UIStackView(arrangedSubviews: [candidateBarView, contentView])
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
        ])
    }

    /// 液态玻璃背景：iOS 26+ 用 UIGlassEffect，低版本退回系统材质。
    private static func makeBackgroundEffectView() -> UIVisualEffectView {
        if #available(iOS 26.0, *) {
            return UIVisualEffectView(effect: UIGlassEffect())
        } else {
            return UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        }
    }

    // 第 1 行：Q W E R T Y U I O P（10 个字母，与原生一致）。
    // 每个字母键挂一个上滑手势（开关在设置里，默认关）：上滑出数字 Q→1 … P→0。
    private func makeRow1() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill
        for letter in ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"] {
            let button = makeLetterButton(letter: letter)
            let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(swipeUpOnLetter(_:)))
            swipeUp.direction = .up
            swipeUp.isEnabled = swipeUpDigitsEnabled
            button.addGestureRecognizer(swipeUp)
            swipeUpRecognizers.append(swipeUp)
            row.addArrangedSubview(button)
        }
        return row
    }

    // 第 2 行：A S D F G H J K L（9 个字母），左右各缩进 12pt。
    private func makeRow2() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = .fill
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        for letter in ["A", "S", "D", "F", "G", "H", "J", "K", "L"] {
            row.addArrangedSubview(makeLetterButton(letter: letter))
        }
        return row
    }

    // 第 3 行：⇧ + Z X C V B N M + ⌫（⇧ 与 ⌫ 各为 1.5 倍宽）。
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
        let backspace = makeKey(title: "⌫", kind: .function, actionID: "backspace",
                                keyValue: "⌫", showsPreview: false)
        backspaceButton = backspace
        row.addArrangedSubview(backspace)
        // 退格左滑清空待上屏拼音（手势认出后会取消点按，不会多删一个）。
        let swipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(swipeLeftOnBackspace(_:)))
        swipeLeft.direction = .left
        backspace.addGestureRecognizer(swipeLeft)
        if let anchor {
            shift.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
            backspace.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
        }
        return row
    }

    // 底行：123，😀（可隐藏），空格（最宽，空白键面只留右下角小“拼”字），⏎/发送。
    // 常驻标点键开时插在空格左侧（，/。）。重填前先清掉旧按钮与旧宽度约束。
    private func fillBottomRow() {
        NSLayoutConstraint.deactivate(bottomRowConstraints)
        bottomRowConstraints = []
        for subview in bottomRow.arrangedSubviews {
            bottomRow.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }

        let numbers = makeKey(title: "123", kind: .function, actionID: "numbers",
                              keyValue: "123", showsPreview: false)
        numbersButton = numbers
        bottomRow.addArrangedSubview(numbers)

        if showEmojiKey {
            let emoji = makeKey(title: "😀", kind: .function, actionID: "emoji",
                                keyValue: "😀", showsPreview: false)
            emoji.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
            bottomRow.addArrangedSubview(emoji)
            bottomRowConstraints.append(
                emoji.widthAnchor.constraint(equalTo: numbers.widthAnchor))
        }

        if spacePunctKey != "off" {
            let punct = makeKey(title: spacePunctKey, kind: .letter, actionID: "spacePunct",
                                keyValue: spacePunctKey, showsPreview: true)
            bottomRow.addArrangedSubview(punct)
            bottomRowConstraints.append(
                punct.widthAnchor.constraint(equalTo: numbers.widthAnchor))
        }

        let space = makeKey(title: "", kind: .space, actionID: "space",
                            keyValue: " ", showsPreview: false)
        spaceButton = space
        bottomRow.addArrangedSubview(space)
        // 空格键右下角的小“拼”字（与原生空格键的“拼”标注一致）。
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
        // 长按空格移光标（开关在设置里）：长按 0.5s 进入移光标模式，再横滑挪光标。
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(spaceLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        longPress.isEnabled = spaceCursorEnabled
        space.addGestureRecognizer(longPress)
        spaceLongPressRecognizer = longPress
        let pan = UIPanGestureRecognizer(target: self, action: #selector(spacePan(_:)))
        pan.isEnabled = spaceCursorEnabled
        space.addGestureRecognizer(pan)
        spacePanRecognizer = pan

        let returnButton = makeKey(title: "⏎", kind: .function, actionID: "return",
                                   keyValue: "⏎", showsPreview: false)
        bottomReturnButton = returnButton
        bottomRow.addArrangedSubview(returnButton)

        // 宽度比：123 : 😀 : 空格 : ⏎ = 1 : 1 : 4 : 1.8；
        // 表情键隐藏时空格 +1，常驻标点键出现时空格 −1（标点键占 1）。
        var spaceMultiplier: CGFloat = 4
        if !showEmojiKey { spaceMultiplier += 1 }
        if spacePunctKey != "off" { spaceMultiplier -= 1 }
        bottomRowConstraints.append(contentsOf: [
            space.widthAnchor.constraint(equalTo: numbers.widthAnchor, multiplier: spaceMultiplier),
            returnButton.widthAnchor.constraint(equalTo: numbers.widthAnchor, multiplier: 1.8),
        ])
        NSLayoutConstraint.activate(bottomRowConstraints)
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

    func applyTheme(_ theme: KeyboardTheme) {
        self.theme = theme
        backgroundColor = theme.keyboardBackground
        // 液态玻璃主题才显示材质背景；深色/浅色用不透明背景色。
        backgroundEffectView.isHidden = theme != .glass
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

    // MARK: - 设置驱动的布局开关（控制器在 applySettings 里调）

    /// 按键字符预览（点按字母键弹出放大气泡），关了只留长按派生符号时的气泡。
    func setKeyPreviewsEnabled(_ enabled: Bool) {
        for button in allKeyButtons where button.actionID == "letter" || button.actionID == "symbol" {
            button.showsPreview = enabled
        }
        symbolsView.setPreviewsEnabled(enabled)
    }

    /// 显示 / 隐藏左下角表情键（隐藏后底行重填，空格自动加宽）。
    func setEmojiKeyVisible(_ visible: Bool) {
        guard visible != showEmojiKey else { return }
        showEmojiKey = visible
        fillBottomRow()
    }

    /// 空格左侧常驻标点键（"off" / "，" / "。"），变了重填底行。
    func setSpacePunctKey(_ punct: String) {
        guard punct != spacePunctKey else { return }
        spacePunctKey = punct
        fillBottomRow()
    }

    /// 首排按键上滑输入数字的开关。
    func setSwipeUpDigitsEnabled(_ enabled: Bool) {
        swipeUpDigitsEnabled = enabled
        for recognizer in swipeUpRecognizers {
            recognizer.isEnabled = enabled
        }
    }

    /// 输入中长按空格移动拼音光标的开关。
    func setSpaceCursorEnabled(_ enabled: Bool) {
        spaceCursorEnabled = enabled
        spaceLongPressRecognizer?.isEnabled = enabled
        spacePanRecognizer?.isEnabled = enabled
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
        case "spacePunct":
            delegate?.keyboardView(self, didTapSpacePunct: sender.keyValue)
        case "backspace":
            delegate?.keyboardViewDidTapBackspace(self)
            delegate?.keyboardViewBackspaceTouchUp(self)
        default:
            break
        }
    }

    // MARK: - 手势

    @objc private func swipeUpOnLetter(_ recognizer: UISwipeGestureRecognizer) {
        guard let button = recognizer.view as? KeyButton,
              let digit = Self.swipeUpDigits[button.keyValue] else { return }
        delegate?.keyboardView(self, didSwipeUpOnLetter: button.keyValue, digit: digit)
    }

    @objc private func swipeLeftOnBackspace(_ recognizer: UISwipeGestureRecognizer) {
        delegate?.keyboardViewDidSwipeLeftOnBackspace(self)
    }

    @objc private func spaceLongPress(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            delegate?.keyboardViewSpaceLongPressBegan(self)
        case .ended, .cancelled, .failed:
            delegate?.keyboardViewSpaceLongPressEnded(self)
        default:
            break
        }
    }

    @objc private func spacePan(_ recognizer: UIPanGestureRecognizer) {
        guard let space = spaceButton else { return }
        let translationX = recognizer.translation(in: space).x
        delegate?.keyboardViewSpacePanChanged(self, translationX: translationX)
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
