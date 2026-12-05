// SymbolsView.swift
// 写简键盘 — 数字符号页（点 123 切入，点 ABC 切回字母页）
// 一页常用数字符号，符号点一下直接上屏（由 KeyboardViewController 处理，
// 上屏前若有未提交的拼音候选先上屏首选）。本视图只负责排键和转发事件。

import UIKit

protocol SymbolsViewDelegate: AnyObject {
/// 点了某个符号键。
func symbolsView(_ view: SymbolsView, didTapSymbol symbol: String)
/// 点了左下角 ABC，回到字母页。
func symbolsViewDidTapABC(_ view: SymbolsView)
/// 点了右下角 ⌫，删一个（与字母页退格同一行为）。
func symbolsViewDidTapDelete(_ view: SymbolsView)
}

final class SymbolsView: UIView {

weak var delegate: SymbolsViewDelegate?

/// 按键音 / 震动：由 KeyboardView 转发 KeyboardViewController 的反馈闭包。
var onKeyPressFeedback: (() -> Void)?

private var theme: KeyboardTheme = .dark
private var allKeyButtons: [KeyButton] = []

// MARK: 符号表（四行）

private let row1Symbols = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
private let row2Symbols = ["，", "。", "？", "！", "；", "：", "“", "”", "‘", "’"]
private let row3Symbols = ["（", "）", "'", "《", "》", "@", "#", "%", "*"]
private let row4Symbols = ["+", "-", "/", "=", "_", "$", "&"]

// MARK: 初始化

override init(frame: CGRect) {
super.init(frame: frame)
buildRows()
applyTheme(.dark)
}

required init?(coder: NSCoder) {
fatalError("init(coder:) has not been implemented")
}

private func buildRows() {
let mainStack = UIStackView()
mainStack.axis = .vertical
mainStack.spacing = 6
mainStack.distribution = .fillEqually
mainStack.translatesAutoresizingMaskIntoConstraints = false
addSubview(mainStack)
NSLayoutConstraint.activate([
mainStack.topAnchor.constraint(equalTo: topAnchor),
mainStack.leadingAnchor.constraint(equalTo: leadingAnchor),
mainStack.trailingAnchor.constraint(equalTo: trailingAnchor),
mainStack.bottomAnchor.constraint(equalTo: bottomAnchor),
])

mainStack.addArrangedSubview(makeRow(symbols: row1Symbols))
mainStack.addArrangedSubview(makeRow(symbols: row2Symbols))
mainStack.addArrangedSubview(makeRow(symbols: row3Symbols))
mainStack.addArrangedSubview(makeBottomRow())
}

/// 一行等宽符号键。
private func makeRow(symbols: [String]) -> UIStackView {
let row = UIStackView()
row.axis = .horizontal
row.spacing = 5
row.distribution = .fillEqually
for symbol in symbols {
let button = makeSymbolButton(symbol: symbol)
row.addArrangedSubview(button)
}
return row
}

/// 底行：[ABC] [＋－／＝＿＄＆] [⌫]，ABC 和 ⌫ 各 1.5 倍宽。
private func makeBottomRow() -> UIStackView {
let row = UIStackView()
row.axis = .horizontal
row.spacing = 5
row.distribution = .fill

let abcButton = KeyButton()
abcButton.configure(title: "ABC", kind:.function, theme: theme,
actionID: "abc", keyValue: "ABC", showsPreview: false)
abcButton.addTarget(self, action: #selector(keyTouchDown(_:)), for:.touchDown)
abcButton.addTarget(self, action: #selector(abcTapped), for:.touchUpInside)
allKeyButtons.append(abcButton)
row.addArrangedSubview(abcButton)

var anchorButton: KeyButton?
for symbol in row4Symbols {
let button = makeSymbolButton(symbol: symbol)
if anchorButton == nil { anchorButton = button}
row.addArrangedSubview(button)
}

let deleteButton = KeyButton()
deleteButton.configure(title: "⌫", kind:.function, theme: theme,
actionID: "backspace", keyValue: "⌫", showsPreview: false)
deleteButton.addTarget(self, action: #selector(keyTouchDown(_:)), for:.touchDown)
deleteButton.addTarget(self, action: #selector(deleteTapped), for:.touchUpInside)
allKeyButtons.append(deleteButton)
row.addArrangedSubview(deleteButton)

// ABC、⌫ 各为 1.5 倍符号键宽。
if let anchor = anchorButton {
abcButton.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
deleteButton.widthAnchor.constraint(equalTo: anchor.widthAnchor, multiplier: 1.5).isActive = true
}
return row
}

private func makeSymbolButton(symbol: String) -> KeyButton {
let button = KeyButton()
button.configure(title: symbol, kind:.letter, theme: theme,
actionID: "symbol", keyValue: symbol, showsPreview: true)
button.addTarget(self, action: #selector(keyTouchDown(_:)), for:.touchDown)
button.addTarget(self, action: #selector(symbolTapped(_:)), for:.touchUpInside)
allKeyButtons.append(button)
return button
}

// MARK: 主题

func applyTheme(_ theme: KeyboardTheme) {
self.theme = theme
backgroundColor = theme.keyboardBackground
for button in allKeyButtons {
button.applyTheme(theme)
}
}

/// 按键字符预览开关（符号键的放大气泡）。
func setPreviewsEnabled(_ enabled: Bool) {
for button in allKeyButtons where button.actionID == "symbol" {
button.showsPreview = enabled
}
}

// MARK: 事件

@objc private func keyTouchDown(_ sender: KeyButton) {
onKeyPressFeedback?()
}

@objc private func symbolTapped(_ sender: KeyButton) {
delegate?.symbolsView(self, didTapSymbol: sender.keyValue)
}

@objc private func abcTapped() {
delegate?.symbolsViewDidTapABC(self)
}

@objc private func deleteTapped() {
delegate?.symbolsViewDidTapDelete(self)
}
}
