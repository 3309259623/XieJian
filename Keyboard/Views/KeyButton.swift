// KeyButton.swift
// 写简键盘 — 单个按键（UIButton 子类）
// 职责：按键外观（液态玻璃 / 深色 / 浅色主题、圆角 6pt）、按下变亮、字母键上方放大预览。
// 预览用 isHighlighted 驱动：UIButton 在触摸按下/松开时自动切换
// isHighlighted，所以不需要自己接管 touches，预览与系统键盘行为一致。

import UIKit

// MARK: - 主题

/// 键盘主题。深色/浅色按任务给定的色值写死；液态玻璃（glass）用半透明
/// 动态色 + 系统材质，随系统浅色/深色自适应（0.2.0 起默认）。
enum KeyboardTheme: String {
    case glass
    case dark
    case light

    /// 主 App 存的是 "glass" / "dark" / "light" 字符串，其他值一律按液态玻璃处理。
    init(themeName: String) {
        switch themeName {
        case "light": self = .light
        case "dark": self = .dark
        default: self = .glass
        }
    }

    var keyboardBackground: UIColor {
        switch self {
        case .glass: return .clear // 背景由 UIVisualEffectView 的材质提供
        case .dark: return UIColor.rgb(0x0A, 0x0A, 0x0A)
        case .light: return UIColor.rgb(0xD1, 0xD5, 0xDB)
        }
    }

    /// 字母键背景（深色 #3E3E42 / 浅色 #FFFFFF；玻璃：半透明白，随系统深浅自适应）。
    var letterKeyBackground: UIColor {
        switch self {
        case .glass:
            return UIColor { traitCollection in
                traitCollection.userInterfaceStyle == .dark
                    ? UIColor(white: 1.0, alpha: 0.20)
                    : UIColor(white: 1.0, alpha: 0.60)
            }
        case .dark: return UIColor.rgb(0x3E, 0x3E, 0x42)
        case .light: return .white
        }
    }

    /// 功能键背景（⇧ / ⌫ / 123 / ⏎ 等，深色 #2A2A2E / 浅色 #ACB0B7；玻璃：半透明灰）。
    var functionKeyBackground: UIColor {
        switch self {
        case .glass:
            return UIColor { traitCollection in
                traitCollection.userInterfaceStyle == .dark
                    ? UIColor(white: 1.0, alpha: 0.12)
                    : UIColor(white: 0.0, alpha: 0.10)
            }
        case .dark: return UIColor.rgb(0x2A, 0x2A, 0x2E)
        case .light: return UIColor.rgb(0xAC, 0xB0, 0xB7)
        }
    }

    /// 按下时的变亮色。
    var letterKeyHighlightedBackground: UIColor {
        switch self {
        case .glass:
            return UIColor { traitCollection in
                traitCollection.userInterfaceStyle == .dark
                    ? UIColor(white: 1.0, alpha: 0.35)
                    : UIColor(white: 1.0, alpha: 0.85)
            }
        case .dark: return UIColor.rgb(0x6E, 0x6E, 0x73)
        case .light: return UIColor.rgb(0xE5, 0xE7, 0xEB)
        }
    }

    var functionKeyHighlightedBackground: UIColor {
        switch self {
        case .glass:
            return UIColor { traitCollection in
                traitCollection.userInterfaceStyle == .dark
                    ? UIColor(white: 1.0, alpha: 0.22)
                    : UIColor(white: 0.0, alpha: 0.18)
            }
        case .dark: return UIColor.rgb(0x4A, 0x4A, 0x4E)
        case .light: return UIColor.rgb(0x9C, 0xA3, 0xAF)
        }
    }

    var keyTextColor: UIColor {
        switch self {
        case .glass: return .label
        case .dark: return .white
        case .light: return .black
        }
    }

    /// 候选栏背景与键盘背景同色（玻璃：透明，材质在键盘根视图上）。
    var candidateBackground: UIColor { keyboardBackground }

    var candidateTextColor: UIColor { keyTextColor }

    /// 音节切分小字（深色 #8E8E93）。
    var syllableTextColor: UIColor {
        switch self {
        case .glass: return .secondaryLabel
        case .dark: return UIColor.rgb(0x8E, 0x8E, 0x93)
        case .light: return UIColor.rgb(0x6B, 0x72, 0x80)
        }
    }

    /// 放大预览气泡的背景：比按键再亮一档。
    var previewBackground: UIColor {
        switch self {
        case .glass: return .systemBackground
        case .dark: return UIColor.rgb(0x5A, 0x5A, 0x5E)
        case .light: return .white
        }
    }

    var previewTextColor: UIColor { keyTextColor }

    /// 次要文字（空格键右下角小“拼”字、灰色麦克风）。
    var secondaryTextColor: UIColor {
        switch self {
        case .glass: return .secondaryLabel
        case .dark: return UIColor.rgb(0xC7, 0xC7, 0xCC)
        case .light: return UIColor.rgb(0x4B, 0x55, 0x63)
        }
    }
}

private extension UIColor {
    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor {
        UIColor(red: CGFloat(r) / 255.0, green: CGFloat(g) / 255.0, blue: CGFloat(b) / 255.0, alpha: 1.0)
    }
}

// MARK: - 按键

final class KeyButton: UIButton {

    enum Kind {
        case letter    // 字母键 / 数字符号键：字母键背景
        case function  // ⇧ / ⌫ / 123 / ⏎ / ABC：功能键背景
        case space     // 空格键：与字母键同色，字号小一档
    }

    /// 调用方用它区分按键身份（"letter" / "backspace" / "return" / "shift" /
    /// "numbers" / "emoji" / "space" / "symbol" / "abc"）。
    var actionID: String = ""

    /// 按下时要上屏/送入 buffer 的值。字母键是小写字母，符号键是符号本身。
    var keyValue: String = ""

    /// 是否在按下时弹出上方放大预览。字母、符号、数字键为 true，
    /// ⇧ / ⌫ / 123 / ⏎ / 空格 / 表情键为 false（与系统键盘一致）。
    var showsPreview: Bool = true

    private var kind: Kind = .letter
    private var theme: KeyboardTheme = .dark

    /// 是否用“锁定”态外观（仅 ⇧ 键在大写锁定时用：背景保持按下色）。
    var usesLockedAppearance: Bool = false {
        didSet { updateBackground() }
    }

    // 放大预览气泡：作为按钮的子视图，放在按钮上方。
    // 注意：按钮 clipsToBounds 保持 false，气泡才能溢出到按钮框外；
    // 圆角靠 layer.cornerRadius（CALayer 自身背景会按圆角裁剪），
    // 不需要 masksToBounds，所以两者不冲突。
    private lazy var previewLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.font = UIFont.systemFont(ofSize: 28, weight: .regular)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.isHidden = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private var previewConstraintsInstalled = false

    // MARK: 配置

    func configure(title: String, kind: Kind, theme: KeyboardTheme,
                   actionID: String, keyValue: String, showsPreview: Bool = true) {
        self.kind = kind
        self.theme = theme
        self.actionID = actionID
        self.keyValue = keyValue
        self.showsPreview = showsPreview
        setTitle(title, for: .normal)
        titleLabel?.font = font(for: kind)
        layer.cornerRadius = 6
        clipsToBounds = false
        applyTheme(theme)
    }

    func applyTheme(_ theme: KeyboardTheme) {
        self.theme = theme
        setTitleColor(theme.keyTextColor, for: .normal)
        previewLabel.backgroundColor = theme.previewBackground
        previewLabel.textColor = theme.previewTextColor
        updateBackground()
    }

    /// 只改标题文字（大小写切换时用），不重置其他配置。
    func updateTitle(_ title: String) {
        setTitle(title, for: .normal)
        previewLabel.text = title
    }

    private func font(for kind: Kind) -> UIFont {
        switch kind {
        case .letter: return UIFont.systemFont(ofSize: 22, weight: .regular)
        case .space: return UIFont.systemFont(ofSize: 16, weight: .regular)
        case .function: return UIFont.systemFont(ofSize: 17, weight: .regular)
        }
    }

    // MARK: 按下状态

    override var isHighlighted: Bool {
        didSet {
            updateBackground()
            updatePreview()
        }
    }

    private func updateBackground() {
        let highlighted = isHighlighted || usesLockedAppearance
        switch kind {
        case .letter, .space:
            backgroundColor = highlighted
                ? theme.letterKeyHighlightedBackground
                : theme.letterKeyBackground
        case .function:
            backgroundColor = highlighted
                ? theme.functionKeyHighlightedBackground
                : theme.functionKeyBackground
        }
    }

    private func updatePreview() {
        guard showsPreview else {
            previewLabel.isHidden = true
            return
        }
        if isHighlighted {
            if !previewConstraintsInstalled {
                addSubview(previewLabel)
                NSLayoutConstraint.activate([
                    previewLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                    previewLabel.bottomAnchor.constraint(equalTo: topAnchor, constant: -6),
                    previewLabel.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 1.3),
                    previewLabel.heightAnchor.constraint(equalToConstant: 48),
                ])
                previewConstraintsInstalled = true
            }
            previewLabel.text = title(for: .normal)
            previewLabel.isHidden = false
            bringSubviewToFront(previewLabel)
        } else {
            previewLabel.isHidden = true
        }
    }
}
