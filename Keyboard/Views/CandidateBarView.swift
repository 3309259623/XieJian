// CandidateBarView.swift
// 写简键盘 — 顶部候选栏（高 40pt）
// 结构：最左侧小字显示当前切分的音节（空格连接，如 "zhong guo"），
// 其后依次排候选词（个数由控制器按 candidateBarCount 传进来，默认 8 个），
// 最右侧 "∨" 展开按钮。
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
}

final class CandidateBarView: UIView {

    weak var delegate: CandidateBarViewDelegate?

    /// 展开列表是否正显示（由 KeyboardViewController 设置，本视图只同步 chevron）。
    var isExpanded: Bool = false {
        didSet { expandButton.setTitle(isExpanded ? "∧" : "∨", for: .normal) }
    }

    // MARK: 子视图

    private let syllableLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        label.textAlignment = .left
        label.lineBreakMode = .byTruncatingTail
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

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
    private var theme: KeyboardTheme = .dark

    // MARK: 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(syllableLabel)
        addSubview(messageLabel)
        addSubview(candidatesStackView)
        addSubview(expandButton)
        NSLayoutConstraint.activate([
            syllableLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            syllableLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            // 音节切分最宽 130pt，超长时截断，候选词优先保证显示空间。
            syllableLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 130),

            candidatesStackView.leadingAnchor.constraint(equalTo: syllableLabel.trailingAnchor, constant: 6),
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
        applyTheme(.dark)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: 刷新

    /// 刷新候选栏。syllables 为 nil 表示当前无输入；
    /// candidates 只传要显示的前 N 个（控制器按 candidateBarCount 截断）。
    func update(syllables: String?, candidates: [String]) {
        messageLabel.isHidden = true
        messageLabel.text = nil

        if let syllables, !syllables.isEmpty {
            syllableLabel.isHidden = false
            syllableLabel.text = syllables
        } else {
            syllableLabel.isHidden = true
            syllableLabel.text = nil
        }

        for button in candidateButtons {
            button.removeFromSuperview()
        }
        candidateButtons = []

        for (index, text) in candidates.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(text, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .regular)
            button.setTitleColor(theme.candidateTextColor, for: .normal)
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.tag = index
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            candidatesStackView.addArrangedSubview(button)
            candidateButtons.append(button)
        }

        // 只有有候选时展开按钮才有意义；候选 ≤ 栏内显示数时点展开
        // 仍可弹出完整列表（由 KeyboardViewController 判断列表是否为空）。
        expandButton.isHidden = candidates.isEmpty
    }

    /// 引擎不可用时的降级提示（如“词典加载失败，仅支持字母直输”）。
    func showMessage(_ text: String) {
        syllableLabel.isHidden = true
        syllableLabel.text = nil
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
        syllableLabel.textColor = theme.syllableTextColor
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

    @objc private func expandTapped() {
        delegate?.candidateBarViewDidTapExpand(self)
    }
}
