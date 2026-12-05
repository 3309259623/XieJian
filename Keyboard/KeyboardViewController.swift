// KeyboardViewController.swift
// 写简键盘 — 键盘扩展入口（UIInputViewController 子类）
// 职责：
//   - 初始化拼音引擎（词典在扩展 bundle 内，mmap；失败则降级为纯字母直输，
//     键盘仍能弹出）；
//   - 每次出现时重读 App Group 里的设置并同步给引擎；
//   - 维护拼音输入串 buffer，驱动候选栏与展开列表；
//   - 正在输入的拼音以 marked text 显示在输入框里（与原生键盘一致），
//     候选栏只排候选词；
//   - 处理空格 / 退格（长按连续删）/ 回车 / ⇧ / 123 / 表情；
//   - 按键音、震动、心跳（viewDidAppear 写 heartbeat.json）。
// 不做的事：不联网、不建后台线程、不放图片资源、不引用任何私有 API、
// 不引用 Rime / Hamster 的任何东西。
// 布局照原生键盘（第 1 行 10 字母、第 2 行 9 字母、第 3 行 ⇧+7 字母+⌫、
// 底行 123/表情/空格/⏎），背景液态玻璃；地球仪与麦克风由 iOS 26+ 的
// 系统底座提供，键盘不自己画（0.1.0 的做法与底座重复、格格不入）。

import UIKit
import AudioToolbox

final class KeyboardViewController: UIInputViewController {

    // MARK: - 常量

    private static let appGroupIdentifier = "group.dev.xiejian.app.XieJian"
    private static let version = "0.2.0"

    // MARK: - 第二阶段接口

    /// 语音输入启动闭包。第二阶段把真正的语音启动闭包赋到这里；入口不在键盘上
    /// （0.2.0 起键盘不再画麦克风键，切换键盘与听写由 iOS 26+ 系统底座提供），
    /// 由主 App 的语音设置页或后续约定的入口触发。
    var dictationHandler: (() -> Void)?

    // MARK: - 状态

    private var keyboardView: KeyboardView!
    private var engine: PinyinEngine?
    private var buffer = ""
    /// 最近一次查到的候选（缓存）。didReceiveMemoryWarning 时清空。
    private var candidates: [Candidate] = []

    private var keySoundEnabled = false
    /// 按键震动样式："off" / "light"（轻柔）/ "crisp"（清脆）。
    private var hapticStyle = "light"
    /// 按键震动强度 0.0–1.0。
    private var hapticIntensity: Double = 0.65
    private var maxCandidates = 50
    /// 候选栏一次显示几个候选词（设置页 5 / 8 / 10，默认 8）；
    /// 与 maxCandidates（引擎返回上限，展开列表用）是两个键，别混。
    private var candidateBarCount = 8
    /// 候选字号："standard" / "large" / "xlarge"。
    private var candidateFontSize = "standard"
    private var theme: KeyboardTheme = .glass
    private var shiftState: ShiftState = .lower
    private var isShowingSymbols = false

    /// 拼音输入串里的光标位置（字符偏移，0...buffer.count；默认在末尾）。
    /// 长按空格移光标时改它；字母进串、退格删字都按它走。
    private var bufferCursor = 0
    /// 上一次点空格的时间（连按两次空格输入句号用）。
    private var lastSpaceTap: Date?
    private var doubleSpacePeriodEnabled = true
    private var autoCloseBracketsEnabled = false
    private var swipeUpDigitsEnabled = false
    private var longPressSpaceCursorEnabled = false
    private var backspaceSwipeHapticEnabled = true
    /// 是否正在长按空格移光标（手势进行中，点按空格不触发）。
    private var isMovingCursor = false
    /// 长按空格滑动的累计位移（pt），每满 24pt 光标挪一格。
    private var spacePanAccumulatedX: CGFloat = 0
    /// 上一次上报的横滑累计位移（算增量用）。
    private var lastSpacePanX: CGFloat = 0

    /// 当前是否在输入框里挂着 marked text（正在输入的拼音串）。
    private var hasMarkedText = false
    /// 正在调用 setMarkedText（同步）：textDidChange 若因此触发，直接忽略，
    /// 不清 buffer（见 textDidChange 的说明）。
    private var isSettingMarkedText = false

    /// 重用一个震动实例：不要每键都 new 一个。样式随设置变，见 applySettings。
    private var impactGenerator = UIImpactFeedbackGenerator(style: .light)

    // 退格长按：按下 0.5s 后开始以每 0.08s 一次连续删。
    private var backspaceTimer: Timer?
    private var backspaceDidRepeat = false

    private var heightConstraint: NSLayoutConstraint?

    // 展开的候选列表（盖在字母区上，由控制器持有——见 CandidateBarView 的注释）。
    private var expandedContainer: UIView!
    private var expandedTableView: UITableView!
    private var expandedTableHeightConstraint: NSLayoutConstraint!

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
        // 主 App 里改了用户词 / 快捷短语，键盘下次出现即生效（不重建引擎）。
        engine?.reloadUserData()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopBackspaceTimer()
        hideExpandedCandidates()
        keyboardView.hideEmojiPanel()
        // 键盘收起时若还有未提交的拼音，把 marked text 还原成普通拼音字母，
        // 别让输入框里留一段没有键盘能接的 marked text。
        if !buffer.isEmpty {
            buffer = ""
            candidates = []
            if hasMarkedText {
                textDocumentProxy.unmarkText()
                hasMarkedText = false
            }
            keyboardView.candidateBarView.update(candidates: [])
        }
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
        keyboardView.candidateBarView.update(candidates: [])
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateReturnKeyTitle()
        // 光标移动 / 外部改动会让未提交的拼音串失效，直接丢弃。
        // 但下面两种情况不是外部改动，不能清：
        //   1. 正在调用 setMarkedText（同步触发）：isSettingMarkedText 为 true；
        //   2. 输入框里挂着我们自己的 marked text（异步触发）：光标前的
        //      文本以 buffer 结尾（marked text 包含在 documentContext 里）。
        // 安全原因：本控制器所有 insertText 的调用点都在插入前已清空 buffer，
        // 所以这里清掉的只会是“光标已不在原处”的陈旧输入串。
        if !buffer.isEmpty {
            if isSettingMarkedText { return }
            if let before = textDocumentProxy.documentContextBeforeInput,
               before.hasSuffix(buffer) {
                return
            }
            clearBuffer()
            hideExpandedCandidates()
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
        heightConstraint = view.heightAnchor.constraint(equalToConstant: 272)
        heightConstraint?.isActive = true
        updateKeyboardHeight()
    }

    private func updateKeyboardHeight() {
        // 横屏（verticalSizeClass == .compact）矮一些，竖屏 272pt。
        // 0.1.0 是 302pt（含 30pt 的地球仪/麦克风窄条）；0.2.0 删掉窄条，
        // 272pt，字母键高与原生接近。
        let compact = traitCollection.verticalSizeClass == .compact
        heightConstraint?.constant = compact ? 216 : 272
    }

    // MARK: - 设置（与主 App 共用同一份，App Group UserDefaults）

    private struct LoadedSettings {
        var engineSettings: EngineSettings
        var keySoundEnabled: Bool
        var hapticStyle: String
        var hapticIntensity: Double
        var maxCandidates: Int
        var candidateBarCount: Int
        var candidateFontSize: String
        var keyPreviewEnabled: Bool
        var showEmojiKey: Bool
        var spacePunctKey: String
        var doubleSpacePeriodEnabled: Bool
        var autoCloseBracketsEnabled: Bool
        var swipeUpDigitsEnabled: Bool
        var longPressSpaceCursorEnabled: Bool
        var backspaceSwipeHapticEnabled: Bool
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
        func doubleValue(_ key: String, default defaultValue: Double) -> Double {
            suite?.object(forKey: key) as? Double ?? defaultValue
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
        engineSettings.neighborCorrectionEnabled = boolValue("neighborCorrectionEnabled", default: true)
        engineSettings.dateShortcutsEnabled = boolValue("dateShortcutsEnabled", default: true)
        engineSettings.emojiSuggestionsEnabled = boolValue("emojiSuggestionsEnabled", default: true)

        // 震动样式：新键优先；没有新键时按旧 hapticsEnabled 开关迁移。
        let hapticStyle: String
        if let saved = suite?.object(forKey: "hapticStyle") as? String {
            hapticStyle = saved
        } else if boolValue("hapticsEnabled", default: true) {
            hapticStyle = "light"
        } else {
            hapticStyle = "off"
        }

        return LoadedSettings(
            engineSettings: engineSettings,
            keySoundEnabled: boolValue("keySoundEnabled", default: false),
            hapticStyle: hapticStyle,
            hapticIntensity: doubleValue("hapticIntensity", default: 0.65),
            maxCandidates: engineSettings.maxCandidates,
            candidateBarCount: intValue("candidateBarCount", default: 8),
            candidateFontSize: stringValue("candidateFontSize", default: "standard"),
            keyPreviewEnabled: boolValue("keyPreviewEnabled", default: true),
            showEmojiKey: boolValue("showEmojiKey", default: true),
            spacePunctKey: stringValue("spacePunctKey", default: "off"),
            doubleSpacePeriodEnabled: boolValue("doubleSpacePeriodEnabled", default: true),
            autoCloseBracketsEnabled: boolValue("autoCloseBracketsEnabled", default: false),
            swipeUpDigitsEnabled: boolValue("swipeUpDigitsEnabled", default: false),
            longPressSpaceCursorEnabled: boolValue("longPressSpaceCursorEnabled", default: false),
            backspaceSwipeHapticEnabled: boolValue("backspaceSwipeHapticEnabled", default: true),
            theme: KeyboardTheme(themeName: stringValue("theme", default: "glass"))
        )
    }

    private func applySettings(_ settings: LoadedSettings) {
        keySoundEnabled = settings.keySoundEnabled
        hapticStyle = settings.hapticStyle
        hapticIntensity = settings.hapticIntensity
        impactGenerator = UIImpactFeedbackGenerator(
            style: hapticStyle == "crisp" ? .medium : .light)
        impactGenerator.prepare()
        maxCandidates = settings.maxCandidates
        candidateBarCount = settings.candidateBarCount
        candidateFontSize = settings.candidateFontSize
        doubleSpacePeriodEnabled = settings.doubleSpacePeriodEnabled
        autoCloseBracketsEnabled = settings.autoCloseBracketsEnabled
        swipeUpDigitsEnabled = settings.swipeUpDigitsEnabled
        longPressSpaceCursorEnabled = settings.longPressSpaceCursorEnabled
        backspaceSwipeHapticEnabled = settings.backspaceSwipeHapticEnabled
        theme = settings.theme
        engine?.updateSettings(settings.engineSettings)
        keyboardView.applyTheme(theme)
        keyboardView.setKeyPreviewsEnabled(settings.keyPreviewEnabled)
        keyboardView.setEmojiKeyVisible(settings.showEmojiKey)
        keyboardView.setSpacePunctKey(settings.spacePunctKey)
        keyboardView.setSwipeUpDigitsEnabled(settings.swipeUpDigitsEnabled)
        keyboardView.setSpaceCursorEnabled(settings.longPressSpaceCursorEnabled)
        keyboardView.candidateBarView.setCandidateFontSize(settings.candidateFontSize)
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
            keyboardView.candidateBarView.update(candidates: [])
            reloadExpandedCandidates()
            updateMarkedText()
            return
        }
        candidates = engine.candidates(for: buffer)
        keyboardView.candidateBarView.update(
            candidates: Array(candidates.prefix(candidateBarCount).map(\.text)))
        reloadExpandedCandidates()
        updateMarkedText()
    }

    /// 把正在输入的拼音串以 marked text 挂到输入框里（与原生键盘一致）：
    /// 用户边敲边在输入框里看到拼音，选词上屏时 insertText 会替换掉它。
    /// buffer 为空时取消 marked text。个别不支持 marked text 的输入框里
    /// setMarkedText 是空操作，候选栏仍正常显示候选词。
    private func updateMarkedText() {
        if buffer.isEmpty {
            if hasMarkedText {
                textDocumentProxy.unmarkText()
                hasMarkedText = false
            }
            return
        }
        isSettingMarkedText = true
        textDocumentProxy.setMarkedText(
            buffer, selectedRange: NSRange(location: bufferCursor, length: 0))
        isSettingMarkedText = false
        hasMarkedText = true
    }

    private func clearBuffer() {
        buffer = ""
        bufferCursor = 0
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
    /// 成对括号与引号自动闭合开时，左半边自动补右半边并把光标移回中间。
    private func commitPendingThenInsert(_ text: String) {
        _ = commitFirstCandidate()
        if autoCloseBracketsEnabled, let closer = Self.bracketPairs[text] {
            textDocumentProxy.insertText(text + closer)
            textDocumentProxy.adjustTextPosition(byOffset: -1)
        } else {
            textDocumentProxy.insertText(text)
        }
    }

    /// 自动闭合的左半边 → 右半边（只含符号页上有的）。
    private static let bracketPairs: [String: String] = [
        "（": "）", "《": "》", "“": "”", "‘": "’",
    ]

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
        // 字母插在 bufferCursor 处（长按空格移光标后，光标可能不在末尾）。
        let index = buffer.index(buffer.startIndex, offsetBy: bufferCursor)
        buffer.insert(Character(letter), at: index)
        bufferCursor += 1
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
        if !buffer.isEmpty, bufferCursor > 0 {
            // 删光标前一个字母（长按空格移光标后，光标可能不在末尾）。
            let index = buffer.index(buffer.startIndex, offsetBy: bufferCursor - 1)
            buffer.remove(at: index)
            bufferCursor -= 1
            refreshCandidates()
        } else if buffer.isEmpty {
            textDocumentProxy.deleteBackward()
        }
    }

    private func handleSpace() {
        if buffer.isEmpty {
            // 连按两次空格输入句号：第二次点下时光标前正好是上一次点的空格，
            // 且前面还有正文（不在文首），删掉空格改插句号。
            let now = Date()
            if doubleSpacePeriodEnabled,
               let last = lastSpaceTap, now.timeIntervalSince(last) < 0.5,
               let before = textDocumentProxy.documentContextBeforeInput,
               before.hasSuffix(" "), before.count >= 2 {
                textDocumentProxy.deleteBackward()
                textDocumentProxy.insertText("。")
                lastSpaceTap = nil
                return
            }
            textDocumentProxy.insertText(" ")
            lastSpaceTap = now
        } else {
            _ = commitFirstCandidate()
            lastSpaceTap = nil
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
        guard hapticStyle != "off" else { return }
        impactGenerator.impactOccurred(intensity: CGFloat(hapticIntensity))
    }

    /// 退格左滑清空时的震动确认（与按键震动共用样式，强度取设置值）。
    private func playSwipeClearFeedback() {
        guard backspaceSwipeHapticEnabled, hapticStyle != "off" else { return }
        impactGenerator.impactOccurred(intensity: CGFloat(hapticIntensity))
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
        default: title = "⏎"
        }
        keyboardView.updateReturnKeyTitle(title)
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
        cell.textLabel?.font = UIFont.systemFont(ofSize: candidateFontSizeValue, weight: .regular)
        cell.textLabel?.textColor = theme.candidateTextColor
        cell.backgroundColor = theme.candidateBackground
        cell.selectionStyle = .default
        return cell
    }

    /// 候选字号（展开列表用，与候选栏同步）：标准 18 / 大 20 / 特大 22。
    private var candidateFontSizeValue: CGFloat {
        switch candidateFontSize {
        case "large": return 20
        case "xlarge": return 22
        default: return 18
        }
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

    func keyboardViewDidSwipeLeftOnBackspace(_ view: KeyboardView) {
        // 退格左滑清空：只清待上屏的拼音串（已有文字不动），再给个震动确认。
        stopBackspaceTimer()
        guard !buffer.isEmpty else { return }
        clearBuffer()
        playSwipeClearFeedback()
    }

    func keyboardView(_ view: KeyboardView, didSwipeUpOnLetter letter: String, digit: String) {
        // 首排按键上滑输入数字（Q→1 … P→0），先把未提交的拼音上屏首选。
        commitPendingThenInsert(digit)
    }

    func keyboardView(_ view: KeyboardView, didTapSpacePunct punct: String) {
        commitPendingThenInsert(punct)
    }

    // MARK: - 长按空格移光标

    func keyboardViewSpaceLongPressBegan(_ view: KeyboardView) {
        guard longPressSpaceCursorEnabled else { return }
        isMovingCursor = true
        spacePanAccumulatedX = 0
        lastSpacePanX = 0
    }

    func keyboardViewSpacePanChanged(_ view: KeyboardView, translationX: CGFloat) {
        guard isMovingCursor else { return }
        spacePanAccumulatedX += translationX - lastSpacePanX
        lastSpacePanX = translationX
        while spacePanAccumulatedX >= 24 {
            moveCursor(by: 1)
            spacePanAccumulatedX -= 24
        }
        while spacePanAccumulatedX <= -24 {
            moveCursor(by: -1)
            spacePanAccumulatedX += 24
        }
    }

    func keyboardViewSpaceLongPressEnded(_ view: KeyboardView) {
        isMovingCursor = false
        spacePanAccumulatedX = 0
        lastSpacePanX = 0
    }

    /// 移光标：有拼音输入串时移拼音串里的光标（bufferCursor），
    /// 空串时移正文光标（系统行为，长按空格滑光标）。
    private func moveCursor(by delta: Int) {
        if !buffer.isEmpty {
            bufferCursor = min(max(bufferCursor + delta, 0), buffer.count)
            refreshCandidates() // 更新 marked text 里的光标位置
        } else {
            textDocumentProxy.adjustTextPosition(byOffset: delta)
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

    func candidateBarView(_ view: CandidateBarView, didLongPressCandidate text: String) {
        // 长按候选删词：只删个人常用词 / 自造词（学习数据里的），词典词不动。
        guard let engine, engine.isLearnedWord(text) else { return }
        engine.removeLearnedWord(text)
        refreshCandidates()
        playSwipeClearFeedback()
    }

    func candidateBarViewDidSwipeDown(_ view: CandidateBarView) {
        showExpandedCandidates()
    }

    func candidateBarViewDidLongPressExpand(_ view: CandidateBarView) {
        dismissKeyboard()
    }
}
