// KeyboardViewController.swift
// 写简键盘 — 键盘扩展入口（UIInputViewController 子类）
// 职责：
//   - 初始化拼音引擎（词典在扩展 bundle 内，mmap；失败则降级为纯字母直输，
//     键盘仍能弹出）；
//   - 每次出现时重读 App Group 里的设置并同步给引擎；
//   - 维护拼音输入串 buffer，驱动候选栏与展开列表；
//   - 处理空格 / 退格（长按连续删）/ 回车 / ⇧ / 123 / 表情 / 🌐 / 🎙；
//   - 按键音、震动、心跳（viewDidAppear 写 heartbeat.json）。
// 不做的事：不联网、不建后台线程、不放图片资源、不引用任何私有 API、
// 不引用 Rime / Hamster 的任何东西。

import UIKit
import AudioToolbox

final class KeyboardViewController: UIInputViewController {

    // MARK: - 常量

    private static let appGroupIdentifier = "group.dev.xiejian.app.XieJian"
    private static let version = "0.1.0"

    // MARK: - 第二阶段接口

    /// 语音输入启动闭包。第一版为 nil：点 🎙 只弹提示“语音输入第二阶段推出”。
    /// 第二阶段把真正的语音启动闭包赋到这里即可，麦克风图标随之恢复正常颜色。
    var dictationHandler: (() -> Void)?

    // MARK: - 状态

    private var keyboardView: KeyboardView!
    private var engine: PinyinEngine?
    private var buffer = ""
    /// 最近一次查到的候选（缓存）。didReceiveMemoryWarning 时清空。
    private var candidates: [Candidate] = []

    private var keySoundEnabled = false
    private var hapticsEnabled = true
    private var maxCandidates = 50
    /// 候选栏一次显示几个候选词（设置页 5 / 8 / 10，默认 8）；
    /// 与 maxCandidates（引擎返回上限，展开列表用）是两个键，别混。
    private var candidateBarCount = 8
    private var theme: KeyboardTheme = .dark
    private var shiftState: ShiftState = .lower
    private var isShowingSymbols = false

    /// 重用一个震动实例：不要每键都 new 一个。
    private let impactGenerator = UIImpactFeedbackGenerator(style: .light)

    // 退格长按：按下 0.5s 后开始以每 0.08s 一次连续删。
    private var backspaceTimer: Timer?
    private var backspaceDidRepeat = false

    private var heightConstraint: NSLayoutConstraint?

    // 展开的候选列表（盖在字母区上，由控制器持有——见 CandidateBarView 的注释）。
    private var expandedContainer: UIView!
    private var expandedTableView: UITableView!
    private var expandedTableHeightConstraint: NSLayoutConstraint!

    private var toastLabel: UILabel?

    // 我们自己提供 🌐 切换键，不需要系统再补一个（只读属性，只能重写 getter，不能赋值）。
    override var needsInputModeSwitchKey: Bool { false }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        impactGenerator.prepare()

        let settings = loadSettings()
        setupKeyboardView()
        setupExpandedCandidatesView()
        setupHeightConstraint()
        initEngine(settings: settings.engineSettings)
        applySettings(settings)
        updateReturnKeyTitle()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 每次出现重读一次设置（主 App 里改了开关，回来就生效）。
        let settings = loadSettings()
        applySettings(settings)
        updateKeyboardHeight()
        updateReturnKeyTitle()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        writeHeartbeat()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopBackspaceTimer()
        hideExpandedCandidates()
        keyboardView.hideEmojiPanel()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateKeyboardHeight()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // 扩展常驻按 30MB 预算：候选缓存是可丢的，清空即可（buffer 保留，
        // 下一次按键会重新查引擎；引擎词典是 mmap，不占堆内存）。
        candidates = []
        hideExpandedCandidates()
        keyboardView.candidateBarView.update(syllables: nil, candidates: [])
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateReturnKeyTitle()
        // 光标移动 / 外部改动会让未提交的拼音串失效，直接丢弃。
        // 安全原因：本控制器所有 insertText 的调用点都在插入前已清空 buffer，
        // 所以这里清掉的只会是“光标已不在原处”的陈旧输入串。
        if !buffer.isEmpty {
            buffer = ""
            candidates = []
            hideExpandedCandidates()
            keyboardView.candidateBarView.update(syllables: nil, candidates: [])
        }
    }

    deinit {
        backspaceTimer?.invalidate()
    }

    // MARK: - 搭建视图

    private func setupKeyboardView() {
        let kv = KeyboardView()
        kv.delegate = self
        kv.candidateBarView.delegate = self
        kv.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(kv)
        NSLayoutConstraint.activate([
            kv.topAnchor.constraint(equalTo: view.topAnchor),
            kv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            kv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            kv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        keyboardView = kv
    }

    private func setupHeightConstraint() {
        heightConstraint = view.heightAnchor.constraint(equalToConstant: 302)
        heightConstraint?.isActive = true
        updateKeyboardHeight()
    }

    private func updateKeyboardHeight() {
        // 横屏（verticalSizeClass == .compact）矮一些，竖屏 302pt。
        let compact = traitCollection.verticalSizeClass == .compact
        heightConstraint?.constant = compact ? 246 : 302
    }

    // MARK: - 设置（与主 App 共用同一份，App Group UserDefaults）

    private struct LoadedSettings {
        var engineSettings: EngineSettings
        var keySoundEnabled: Bool
        var hapticsEnabled: Bool
        var maxCandidates: Int
        var candidateBarCount: Int
        var theme: KeyboardTheme
    }

    private func loadSettings() -> LoadedSettings {
        // 拿不到 suite（无完全访问时可能发生）就用内置默认值。
        let suite = UserDefaults(suiteName: Self.appGroupIdentifier)

        func boolValue(_ key: String, default defaultValue: Bool) -> Bool {
            suite?.object(forKey: key) as? Bool ?? defaultValue
        }
        func intValue(_ key: String, default defaultValue: Int) -> Int {
            suite?.object(forKey: key) as? Int ?? defaultValue
        }
        func stringValue(_ key: String, default defaultValue: String) -> String {
            suite?.object(forKey: key) as? String ?? defaultValue
        }

        var engineSettings = EngineSettings()
        engineSettings.fuzzyEnabled = boolValue("fuzzyEnabled", default: true)
        let fuzzyRawValues = suite?.object(forKey: "fuzzyGroups") as? [String]
            ?? ["zhZ", "chC", "shS", "nL", "angAn", "engEn", "ingIn"]
        engineSettings.fuzzyGroups = Set(fuzzyRawValues.compactMap { FuzzyGroup(rawValue: $0) })
        engineSettings.jianpinEnabled = boolValue("jianpinEnabled", default: true)
        engineSettings.maxCandidates = intValue("maxCandidates", default: 50)
        engineSettings.learnEnabled = boolValue("learnEnabled", default: true)

        return LoadedSettings(
            engineSettings: engineSettings,
            keySoundEnabled: boolValue("keySoundEnabled", default: false),
            hapticsEnabled: boolValue("hapticsEnabled", default: true),
            maxCandidates: engineSettings.maxCandidates,
            candidateBarCount: intValue("candidateBarCount", default: 8),
            theme: KeyboardTheme(themeName: stringValue("theme", default: "dark"))
        )
    }

    private func applySettings(_ settings: LoadedSettings) {
        keySoundEnabled = settings.keySoundEnabled
        hapticsEnabled = settings.hapticsEnabled
        maxCandidates = settings.maxCandidates
        candidateBarCount = settings.candidateBarCount
        theme = settings.theme
        engine?.updateSettings(settings.engineSettings)
        keyboardView.applyTheme(theme)
        keyboardView.setMicrophoneEnabled(dictationHandler != nil)
        view.backgroundColor = theme.keyboardBackground
        // 设置变了，已查出的候选可能不再适用，有输入串就重查一次。
        if !buffer.isEmpty {
            refreshCandidates()
        }
    }

    // MARK: - 引擎初始化

    private func initEngine(settings: EngineSettings) {
        guard let dictionaryURL = Bundle.main.url(forResource: "dict", withExtension: "bin") else {
            enterDegradedMode()
            return
        }
        // 拿不到共享容器就传 nil：表示无完全访问，学习只做内存内。
        let userDataDirectory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier)
        do {
            engine = try PinyinEngine(dictionaryURL: dictionaryURL,
                                      userDataDirectory: userDataDirectory,
                                      settings: settings)
        } catch {
            // 初始化失败也要能弹出键盘：降级成纯字母直输。
            engine = nil
            enterDegradedMode()
        }
    }

    private func enterDegradedMode() {
        keyboardView.candidateBarView.showMessage("词典加载失败，仅支持字母直输")
    }

    // MARK: - 心跳

    private func writeHeartbeat() {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) else {
            return // 无完全访问时写不进去是正常的，静默忽略。
        }
        let payload: [String: Any] = [
            "lastSeen": ISO8601DateFormatter().string(from: Date()),
            "hasFullAccess": hasFullAccess,
            "version": Self.version,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        try? data.write(to: containerURL.appendingPathComponent("heartbeat.json"),
                        options: [.atomic])
    }

    // MARK: - 候选刷新与上屏

    private func refreshCandidates() {
        guard let engine else {
            candidates = []
            enterDegradedMode()
            return
        }
        guard !buffer.isEmpty else {
            candidates = []
            keyboardView.candidateBarView.update(syllables: nil, candidates: [])
            reloadExpandedCandidates()
            return
        }
        candidates = engine.candidates(for: buffer)
        // 音节切分取首选候选的 syllables（如 "zhong guo"），无声调。
        let syllables = candidates.first?.syllables.joined(separator: " ")
        keyboardView.candidateBarView.update(
            syllables: syllables,
            candidates: Array(candidates.prefix(candidateBarCount).map(\.text)))
        reloadExpandedCandidates()
    }

    private func clearBuffer() {
        buffer = ""
        refreshCandidates()
    }

    private func commitCandidate(at index: Int) {
        guard index >= 0, index < candidates.count else { return }
        let candidate = candidates[index]
        engine?.commit(candidate: candidate,
                       precedingText: textDocumentProxy.documentContextBeforeInput)
        hideExpandedCandidates()
        textDocumentProxy.insertText(candidate.text)
        clearBuffer()
    }

    /// 上屏首选候选（空格 / 回车 / 标点前的默认行为）。
    /// - 返回值：是否消费了这次按键（有输入串时总为 true）。
    /// - 注意：输入串查不到任何候选时，把输入串原文直接上屏（不让按键无反应）。
    @discardableResult
    private func commitFirstCandidate() -> Bool {
        guard !buffer.isEmpty else { return false }
        if candidates.isEmpty {
            let raw = buffer
            hideExpandedCandidates()
            textDocumentProxy.insertText(raw)
            clearBuffer()
            return true
        }
        commitCandidate(at: 0)
        return true
    }

    /// 先把未提交的拼音上屏首选，再插入给定的文本（符号 / 标点 / 表情）。
    private func commitPendingThenInsert(_ text: String) {
        _ = commitFirstCandidate()
        textDocumentProxy.insertText(text)
    }

    // MARK: - 按键行为

    private func handleLetter(_ letter: String) {
        guard engine != nil else {
            // 降级模式：纯字母直输，仍响应大小写状态。
            textDocumentProxy.insertText(shiftState == .lower ? letter : letter.uppercased())
            if shiftState == .upper {
                setShiftState(.lower)
            }
            return
        }
        if shiftState != .lower {
            // 大写状态下敲字母直接上屏大写字母，先提交未提交的拼音候选。
            _ = commitFirstCandidate()
            textDocumentProxy.insertText(letter.uppercased())
            if shiftState == .upper {
                setShiftState(.lower)
            }
            return
        }
        // 'v' 直接进 buffer（引擎内部把 v 当 ü 处理）。
        buffer.append(letter)
        refreshCandidates()
    }

    /// 隔音符 '：有拼音输入串时进 buffer（引擎按 ' 切分音节，如 xi'an）；
    /// 空串时直接上屏一个 '。符号页第 3 行有这个键。
    private func handleApostrophe() {
        guard !buffer.isEmpty else {
            textDocumentProxy.insertText("'")
            return
        }
        guard !buffer.hasSuffix("'") else { return } // 连续两个 ' 无意义
        buffer.append("'")
        refreshCandidates()
    }

    private func handleBackspaceOnce() {
        if !buffer.isEmpty {
            buffer.removeLast()
            refreshCandidates()
        } else {
            textDocumentProxy.deleteBackward()
        }
    }

    private func handleSpace() {
        if buffer.isEmpty {
            textDocumentProxy.insertText(" ")
        } else {
            _ = commitFirstCandidate()
        }
    }

    private func handleReturn() {
        if buffer.isEmpty {
            textDocumentProxy.insertText("\n")
        } else {
            // 拼音输入中时先上屏首选，不换行（防误触）。
            _ = commitFirstCandidate()
        }
    }

    private func setShiftState(_ state: ShiftState) {
        shiftState = state
        keyboardView.setShiftState(state)
    }

    private func toggleSymbols() {
        isShowingSymbols.toggle()
        keyboardView.showSymbols(isShowingSymbols)
        hideExpandedCandidates()
    }

    // MARK: - 退格长按

    private func startBackspaceTimer() {
        stopBackspaceTimer()
        backspaceDidRepeat = false
        let timer = Timer.scheduledTimer(timeInterval: 0.08, target: self,
                                         selector: #selector(backspaceRepeatTick),
                                         userInfo: nil, repeats: true)
        // 按下 0.5s 后才开始连续删。定时器必须进 .common modes，
        // 否则手指按住时 run loop 处于 tracking mode，默认 mode 的定时器不触发。
        timer.fireDate = Date(timeIntervalSinceNow: 0.5)
        RunLoop.main.add(timer, forMode: .common)
        backspaceTimer = timer
    }

    private func stopBackspaceTimer() {
        backspaceTimer?.invalidate()
        backspaceTimer = nil
    }

    @objc private func backspaceRepeatTick() {
        backspaceDidRepeat = true
        handleBackspaceOnce()
    }

    // MARK: - 按键反馈

    private func playKeyFeedback() {
        if keySoundEnabled {
            AudioServicesPlaySystemSound(1104)
        }
        if hapticsEnabled {
            impactGenerator.impactOccurred()
        }
    }

    // MARK: - 发送键文案

    private func updateReturnKeyTitle() {
        let title: String
        switch textDocumentProxy.returnKeyType {
        case .send: title = "发送"
        case .search: title = "搜索"
        case .go: title = "前往"
        case .done: title = "完成"
        case .next: title = "下一项"
        default: title = "换行"
        }
        keyboardView.updateReturnKeyTitle(title)
    }

    // MARK: - 小提示（toast）

    private func showToast(_ text: String) {
        toastLabel?.removeFromSuperview()
        toastLabel?.layer.removeAllAnimations()
        let label = UILabel()
        // 前后各垫两个空格当内边距（UILabel 没有 contentInsets）。
        label.text = "  \(text)  "
        label.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        label.textAlignment = .center
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.heightAnchor.constraint(equalToConstant: 36),
            label.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
        ])
        // 让 label 按文字自适应宽度（intrinsic content size 提供宽度，
        // 这里只给高度与最大宽度约束）。
        toastLabel = label
        UIView.animate(withDuration: 0.3, delay: 1.4, options: [], animations: {
            label.alpha = 0
        }, completion: { _ in
            label.removeFromSuperview()
            if self.toastLabel === label { self.toastLabel = nil }
        })
    }
}

// MARK: - 展开的候选列表

extension KeyboardViewController: UITableViewDataSource, UITableViewDelegate {

    private func setupExpandedCandidatesView() {
        let container = UIView()
        container.isHidden = true
        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)

        let tableView = UITableView()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "CandidateCell")
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 44
        tableView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(tableView)

        // 列表下方的空白区：点一下收起。
        let dismissButton = UIButton(type: .custom)
        dismissButton.addTarget(self, action: #selector(expandedDismissTapped), for: .touchUpInside)
        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(dismissButton)

        let tableHeight = tableView.heightAnchor.constraint(equalToConstant: 220)
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: keyboardView.candidateBarView.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.topAnchor.constraint(equalTo: container.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            tableHeight,
            dismissButton.topAnchor.constraint(equalTo: tableView.bottomAnchor),
            dismissButton.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            dismissButton.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            dismissButton.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        expandedContainer = container
        expandedTableView = tableView
        expandedTableHeightConstraint = tableHeight
    }

    /// 展开列表的高度：每行 44pt，最多 220pt。
    private func expandedListHeight() -> CGFloat {
        min(CGFloat(min(candidates.count, maxCandidates) * 44), 220)
    }

    private func reloadExpandedCandidates() {
        guard !expandedContainer.isHidden else { return }
        if candidates.isEmpty {
            hideExpandedCandidates()
            return
        }
        expandedTableHeightConstraint.constant = expandedListHeight()
        expandedTableView.reloadData()
    }

    private func showExpandedCandidates() {
        guard !candidates.isEmpty else { return }
        expandedTableHeightConstraint.constant = expandedListHeight()
        expandedTableView.reloadData()
        expandedTableView.backgroundColor = theme.candidateBackground
        expandedContainer.backgroundColor = theme.keyboardBackground
        expandedContainer.isHidden = false
        view.bringSubviewToFront(expandedContainer)
        keyboardView.candidateBarView.isExpanded = true
    }

    private func hideExpandedCandidates() {
        guard !expandedContainer.isHidden else { return }
        expandedContainer.isHidden = true
        keyboardView.candidateBarView.isExpanded = false
    }

    @objc private func expandedDismissTapped() {
        hideExpandedCandidates()
    }

    // MARK: UITableViewDataSource / Delegate

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        min(candidates.count, maxCandidates)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "CandidateCell", for: indexPath)
        cell.textLabel?.text = candidates[indexPath.row].text
        cell.textLabel?.font = UIFont.systemFont(ofSize: 18, weight: .regular)
        cell.textLabel?.textColor = theme.candidateTextColor
        cell.backgroundColor = theme.candidateBackground
        cell.selectionStyle = .default
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        commitCandidate(at: indexPath.row)
    }
}

// MARK: - KeyboardViewDelegate

extension KeyboardViewController: KeyboardViewDelegate {

    func keyboardViewDidPressAnyKey(_ view: KeyboardView) {
        playKeyFeedback()
    }

    func keyboardView(_ view: KeyboardView, didTapLetter letter: String) {
        handleLetter(letter)
    }

    func keyboardView(_ view: KeyboardView, didTapPunctuation punct: String) {
        commitPendingThenInsert(punct)
    }

    func keyboardViewDidTapSpace(_ view: KeyboardView) {
        handleSpace()
    }

    func keyboardViewDidTapReturn(_ view: KeyboardView) {
        handleReturn()
    }

    func keyboardViewDidTapShift(_ view: KeyboardView) {
        switch shiftState {
        case .lower: setShiftState(.upper)
        case .upper: setShiftState(.locked)
        case .locked: setShiftState(.lower)
        }
    }

    func keyboardViewDidTapNumbersToggle(_ view: KeyboardView) {
        toggleSymbols()
    }

    func keyboardViewDidTapEmojiButton(_ view: KeyboardView) {
        if view.isEmojiPanelVisible {
            view.hideEmojiPanel()
        } else {
            view.showEmojiPanel()
        }
    }

    func keyboardView(_ view: KeyboardView, didSelectEmoji emoji: String) {
        commitPendingThenInsert(emoji)
    }

    func keyboardViewDidTapGlobe(_ view: KeyboardView) {
        advanceToNextInputMode()
    }

    func keyboardViewDidTapMicrophone(_ view: KeyboardView) {
        if let handler = dictationHandler {
            handler()
        } else {
            showToast("语音输入第二阶段推出")
        }
    }

    func keyboardViewBackspaceTouchDown(_ view: KeyboardView) {
        startBackspaceTimer()
    }

    func keyboardViewBackspaceTouchUp(_ view: KeyboardView) {
        stopBackspaceTimer()
    }

    func keyboardViewDidTapBackspace(_ view: KeyboardView) {
        // 长按已连续删过就不再补删一次。
        if !backspaceDidRepeat {
            handleBackspaceOnce()
        }
    }

    func keyboardView(_ view: KeyboardView, didTapSymbol symbol: String) {
        // 隔音符不走“先上屏候选再插符号”的路：它要进 buffer 参与切分。
        if symbol == "'" {
            handleApostrophe()
            return
        }
        commitPendingThenInsert(symbol)
    }

    func keyboardViewDidTapSymbolsABC(_ view: KeyboardView) {
        toggleSymbols()
    }
}

// MARK: - CandidateBarViewDelegate

extension KeyboardViewController: CandidateBarViewDelegate {

    func candidateBarView(_ view: CandidateBarView, didSelectCandidateAt index: Int) {
        commitCandidate(at: index)
    }

    func candidateBarViewDidTapExpand(_ view: CandidateBarView) {
        if expandedContainer.isHidden {
            showExpandedCandidates()
        } else {
            hideExpandedCandidates()
        }
    }
}
