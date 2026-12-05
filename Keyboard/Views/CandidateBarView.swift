// CandidateBarView.swift
// 写简键盘 — 顶部候选栏（高 40pt）
// 结构：候选词横向排布（个数由控制器按 candidateBarCount 传进来，默认 8 个），
// 最右侧 "∨" 展开按钮。
// 正在输入的拼音不再在栏里显示：0.2.0 起拼音以 marked text 形式显示在
// 输入框里（与原生键盘一致），栏里只排候选词。
// 展开后的可滚动候选列表由 KeyboardViewController 持有并展示
// （列表要盖住字母区、接收列表区域内的触摸，不能做成候选栏的子视图——
// 40pt 高的父视图收不到超出自身 bounds 的触摸）；
// 本视图只负责把“点展开 / 点候选”这两个事件通过 delegate 交出去。

import UIKit

protocol CandidateBarViewDelegate: AnyObject {
    /// 点了候选栏里的某个候选词，index 是它在当前候选数组里的下标。
    func candidateBarView(_ view: CandidateBarView, didSelectCandidateAt index: Int)
    /// 点了最右侧的展开按钮。
    func candidateBarViewDidTapExpand(_ view: CandidateBarView)
    /// 长按某个候选词（只删个人常用词 / 自造词，词典词不动，由控制器判断）。
    func candidateBarView(_ view: CandidateBarView, didLongPressCandidate text: String)
    /// 下拉候选栏：展开全部候选。
    func candidateBarViewDidSwipeDown(_ view: CandidateBarView)
    /// 长按 ∨：收起键盘。
    func candidateBarViewDidLongPressExpand(_ view: CandidateBarView)
}

final class CandidateBarView: UIView {

    weak var delegate: CandidateBarViewDelegate?

    /// 展开列表是否正显示（由 KeyboardViewController 设置，本视图只同步 chevron）。
    var isExpanded: Bool = false {
        didSet { expandButton.setTitle(isExpanded ? "∧" : "∨", for: .normal) }
    }

    // MARK: 子视图

    /// 引擎降级（词典加载失败）时显示的提示，平时隐藏。
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        label.textAlignment = .center
        label.isHidden = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let candidatesStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 2
        stack.distribution = .fill
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private lazy var expandButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("∨", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .regular)
        button.addTarget(self, action: #selector(expandTapped), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }()

    private var candidateButtons: [UIButton] = []
    private var theme: KeyboardTheme = .glass
    /// 候选字号："standard" / "large" / "xlarge"。
    private var candidateFontSize = "standard"

    /// 候选字号（标准 17 / 大 19 / 特大 21），与展开列表同步。
    private var candidateFontSizeValue: CGFloat {
        switch candidateFontSize {
        case "large": return 19
        case "xlarge": return 21
        default: return 17
        }
    }

    /// 设置候选字号（主 App 手感设置里改，控制器调过来）。
    func setCandidateFontSize(_ size: String) {
        candidateFontSize = size
        for button in candidateButtons {
            button.titleLabel?.font = UIFont.systemFont(ofSize: candidateFontSizeValue, weight: .regular)
        }
    }

    // MARK: 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(messageLabel)
        addSubview(candidatesStackView)
        addSubview(expandButton)
        // 下拉候选栏展开全部候选。
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(barSwipedDown(_:)))
        swipeDown.direction = .down
        addGestureRecognizer(swipeDown)
        // 长按 ∨ 收起键盘。
        let expandLongPress = UILongPressGestureRecognizer(target: self, action: #selector(expandLongPressed(_:)))
        expandLongPress.minimumPressDuration = 0.5
        expandButton.addGestureRecognizer(expandLongPress)
        NSLayoutConstraint.activate([
            candidatesStackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            candidatesStackView.trailingAnchor.constraint(equalTo: expandButton.leadingAnchor, constant: -2),
            candidatesStackView.topAnchor.constraint(equalTo: topAnchor),
            candidatesStackView.bottomAnchor.constraint(equalTo: bottomAnchor),

            expandButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            expandButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            expandButton.widthAnchor.constraint(equalToConstant: 28),
            expandButton.heightAnchor.constraint(equalToConstant: 40),

            messageLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            messageLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            messageLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyTheme(.glass)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 刷新

    /// 刷新候选栏。candidates 只传要显示的前 N 个（控制器按 candidateBarCount 截断）。
    func update(candidates: [String]) {
        messageLabel.isHidden = true
        messageLabel.text = nil

        for button in candidateButtons {
            button.removeFromSuperview()
        }
        candidateButtons = []

        for (index, text) in candidates.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(text, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: candidateFontSizeValue, weight: .regular)
            button.setTitleColor(theme.candidateTextColor, for: .normal)
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.tag = index
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            // 长按候选删词（只删个人常用词 / 自造词，由控制器判断是不是可删的词）。
            let longPress = UILongPressGestureRecognizer(target: self, action: #selector(candidateLongPressed(_:)))
            longPress.minimumPressDuration = 0.5
            button.addGestureRecognizer(longPress)
            candidatesStackView.addArrangedSubview(button)
            candidateButtons.append(button)
        }

        // 只有有候选时展开按钮才有意义；候选 ≤ 栏内显示数时点展开
        // 仍可弹出完整列表（由 KeyboardViewController 判断列表是否为空）。
        expandButton.isHidden = candidates.isEmpty
    }

    /// 引擎不可用时的降级提示（如“词典加载失败，仅支持字母直输”）。
    func showMessage(_ text: String) {
        for button in candidateButtons {
            button.removeFromSuperview()
        }
        candidateButtons = []
        expandButton.isHidden = true
        messageLabel.isHidden = false
        messageLabel.text = text
    }

    func applyTheme(_ theme: KeyboardTheme) {
        self.theme = theme
        backgroundColor = theme.candidateBackground
        messageLabel.textColor = theme.syllableTextColor
        expandButton.setTitleColor(theme.candidateTextColor, for: .normal)
        for button in candidateButtons {
            button.setTitleColor(theme.candidateTextColor, for: .normal)
        }
    }

    // MARK: 事件

    @objc private func candidateTapped(_ sender: UIButton) {
        delegate?.candidateBarView(self, didSelectCandidateAt: sender.tag)
    }

    @objc private func candidateLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began,
              let button = recognizer.view as? UIButton,
              let text = button.title(for: .normal) else { return }
        delegate?.candidateBarView(self, didLongPressCandidate: text)
    }

    @objc private func barSwipedDown(_ recognizer: UISwipeGestureRecognizer) {
        delegate?.candidateBarViewDidSwipeDown(self)
    }

    @objc private func expandLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        delegate?.candidateBarViewDidLongPressExpand(self)
    }

    @objc private func expandTapped() {
        delegate?.candidateBarViewDidTapExpand(self)
    }
}
