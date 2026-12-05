import Foundation

/// 与键盘扩展共用的设置。同一套键、同一套默认值。
///
/// 存储位置：App Group 共享容器 `group.dev.xiejian.app.XieJian` 里的
/// `UserDefaults(suiteName:)`。拿不到 suite 时退回 `UserDefaults.standard`
///（自签安装时，若签名用的描述文件不包含该 App Group，共享容器不可用，
/// 键盘与主 App 会各自退回默认值——见 README「App Group 自签风险」）。
final class SettingsStore: ObservableObject {

    static let appGroupID = "group.dev.xiejian.app.XieJian"

    /// 共享 UserDefaults；拿不到 App Group 时退回 standard。
    static let sharedDefaults: UserDefaults =
        UserDefaults(suiteName: appGroupID) ?? .standard

    enum Key {
        static let fuzzyEnabled = "fuzzyEnabled"
        static let fuzzyGroups = "fuzzyGroups"
        static let jianpinEnabled = "jianpinEnabled"
        static let maxCandidates = "maxCandidates"
        /// 候选栏一次显示几个候选词（5 / 8 / 10）。与 maxCandidates 区分：
        /// maxCandidates 是引擎返回的候选上限（默认 50，展开列表用），不直接展示。
        static let candidateBarCount = "candidateBarCount"
        static let keySoundEnabled = "keySoundEnabled"
        static let hapticsEnabled = "hapticsEnabled"
        /// 按键震动样式："off"（关闭）/ "light"（轻柔）/ "crisp"（清脆）。
        /// 0.2.0 起替代 hapticsEnabled 开关（旧键只在首次迁移时读一次）。
        static let hapticStyle = "hapticStyle"
        /// 按键震动强度 0.0–1.0，默认 0.65。
        static let hapticIntensity = "hapticIntensity"
        static let learnEnabled = "learnEnabled"
        static let theme = "theme"
        static let voiceEnabled = "voiceEnabled"
        /// 候选字号："standard"（标准）/ "large"（大）/ "xlarge"（特大）。
        static let candidateFontSize = "candidateFontSize"
        /// 按键字符预览（点按字母键弹出放大气泡），默认开。
        static let keyPreviewEnabled = "keyPreviewEnabled"
        /// 显示左下角表情键，默认开；关了隐藏表情键，空格与 123 自动加宽。
        static let showEmojiKey = "showEmojiKey"
        /// 空格左侧常驻标点键："off"（关闭）/ "，" / "。"，默认关闭。
        static let spacePunctKey = "spacePunctKey"
        /// 连按两次空格输入句号，默认开。
        static let doubleSpacePeriodEnabled = "doubleSpacePeriodEnabled"
        /// 成对括号与引号自动闭合，默认关。
        static let autoCloseBracketsEnabled = "autoCloseBracketsEnabled"
        /// 首排按键上滑输入数字（Q–P 上滑出 1–0），默认关。
        static let swipeUpDigitsEnabled = "swipeUpDigitsEnabled"
        /// 输入中长按空格移动拼音光标，默认关。
        static let longPressSpaceCursorEnabled = "longPressSpaceCursorEnabled"
        /// 退格左滑清空时给震动确认，默认开。
        static let backspaceSwipeHapticEnabled = "backspaceSwipeHapticEnabled"
        /// 盲打邻键纠错，默认开。
        static let neighborCorrectionEnabled = "neighborCorrectionEnabled"
        /// 日期与时间快捷候选（riqi/rq、shijian/sj、xingqi/xq），默认开。
        static let dateShortcutsEnabled = "dateShortcutsEnabled"
        /// 候选栏表情与旗帜联想，默认开。
        static let emojiSuggestionsEnabled = "emojiSuggestionsEnabled"
    }

    /// 默认开启的模糊音分组（rawValue 数组）。
    static let defaultFuzzyGroups: [String] =
        ["zhZ", "chC", "shS", "nL", "angAn", "engEn", "ingIn"]

    private let defaults: UserDefaults

    @Published var fuzzyEnabled: Bool {
        didSet { defaults.set(fuzzyEnabled, forKey: Key.fuzzyEnabled) }
    }
    @Published var fuzzyGroups: [String] {
        didSet { defaults.set(fuzzyGroups, forKey: Key.fuzzyGroups) }
    }
    @Published var jianpinEnabled: Bool {
        didSet { defaults.set(jianpinEnabled, forKey: Key.jianpinEnabled) }
    }
    @Published var maxCandidates: Int {
        didSet { defaults.set(maxCandidates, forKey: Key.maxCandidates) }
    }
    /// 候选栏一次显示几个候选词（5 / 8 / 10），默认 8。
    @Published var candidateBarCount: Int {
        didSet { defaults.set(candidateBarCount, forKey: Key.candidateBarCount) }
    }
    @Published var keySoundEnabled: Bool {
        didSet { defaults.set(keySoundEnabled, forKey: Key.keySoundEnabled) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Key.hapticsEnabled) }
    }
    /// 按键震动样式："off" / "light" / "crisp"，默认 "light"（轻柔）。
    @Published var hapticStyle: String {
        didSet { defaults.set(hapticStyle, forKey: Key.hapticStyle) }
    }
    /// 按键震动强度 0.0–1.0，默认 0.65。
    @Published var hapticIntensity: Double {
        didSet { defaults.set(hapticIntensity, forKey: Key.hapticIntensity) }
    }
    @Published var learnEnabled: Bool {
        didSet { defaults.set(learnEnabled, forKey: Key.learnEnabled) }
    }
    /// 候选字号："standard" / "large" / "xlarge"，默认 "standard"。
    @Published var candidateFontSize: String {
        didSet { defaults.set(candidateFontSize, forKey: Key.candidateFontSize) }
    }
    @Published var keyPreviewEnabled: Bool {
        didSet { defaults.set(keyPreviewEnabled, forKey: Key.keyPreviewEnabled) }
    }
    @Published var showEmojiKey: Bool {
        didSet { defaults.set(showEmojiKey, forKey: Key.showEmojiKey) }
    }
    /// 空格左侧常驻标点键："off" / "，" / "。"，默认 "off"。
    @Published var spacePunctKey: String {
        didSet { defaults.set(spacePunctKey, forKey: Key.spacePunctKey) }
    }
    @Published var doubleSpacePeriodEnabled: Bool {
        didSet { defaults.set(doubleSpacePeriodEnabled, forKey: Key.doubleSpacePeriodEnabled) }
    }
    @Published var autoCloseBracketsEnabled: Bool {
        didSet { defaults.set(autoCloseBracketsEnabled, forKey: Key.autoCloseBracketsEnabled) }
    }
    @Published var swipeUpDigitsEnabled: Bool {
        didSet { defaults.set(swipeUpDigitsEnabled, forKey: Key.swipeUpDigitsEnabled) }
    }
    @Published var longPressSpaceCursorEnabled: Bool {
        didSet { defaults.set(longPressSpaceCursorEnabled, forKey: Key.longPressSpaceCursorEnabled) }
    }
    @Published var backspaceSwipeHapticEnabled: Bool {
        didSet { defaults.set(backspaceSwipeHapticEnabled, forKey: Key.backspaceSwipeHapticEnabled) }
    }
    @Published var neighborCorrectionEnabled: Bool {
        didSet { defaults.set(neighborCorrectionEnabled, forKey: Key.neighborCorrectionEnabled) }
    }
    @Published var dateShortcutsEnabled: Bool {
        didSet { defaults.set(dateShortcutsEnabled, forKey: Key.dateShortcutsEnabled) }
    }
    @Published var emojiSuggestionsEnabled: Bool {
        didSet { defaults.set(emojiSuggestionsEnabled, forKey: Key.emojiSuggestionsEnabled) }
    }
    /// "glass" / "dark" / "light"，默认 "glass"（液态玻璃，随系统深浅自适应）。
    @Published var theme: String {
        didSet { defaults.set(theme, forKey: Key.theme) }
    }
    /// 语音开关，第二阶段用；第一版只存着备用。
    @Published var voiceEnabled: Bool {
        didSet { defaults.set(voiceEnabled, forKey: Key.voiceEnabled) }
    }

    var isDark: Bool { theme == "dark" }

    init(defaults: UserDefaults = SettingsStore.sharedDefaults) {
        self.defaults = defaults
        // 注意：property observer 在 init 内赋值时不会触发，所以这里直接读、
        // 下面一次性赋初值，不会重复写回。
        self.fuzzyEnabled = defaults.object(forKey: Key.fuzzyEnabled) as? Bool ?? true
        self.fuzzyGroups = defaults.object(forKey: Key.fuzzyGroups) as? [String]
            ?? SettingsStore.defaultFuzzyGroups
        self.jianpinEnabled = defaults.object(forKey: Key.jianpinEnabled) as? Bool ?? true
        self.maxCandidates = defaults.object(forKey: Key.maxCandidates) as? Int ?? 50
        self.candidateBarCount = defaults.object(forKey: Key.candidateBarCount) as? Int ?? 8
        self.keySoundEnabled = defaults.object(forKey: Key.keySoundEnabled) as? Bool ?? false
        self.hapticsEnabled = defaults.object(forKey: Key.hapticsEnabled) as? Bool ?? true
        // 震动样式：新键优先；没有新键时按旧开关迁移（关 → "off"，开 → "light"）。
        self.hapticStyle = defaults.object(forKey: Key.hapticStyle) as? String
            ?? (self.hapticsEnabled ? "light" : "off")
        self.hapticIntensity = defaults.object(forKey: Key.hapticIntensity) as? Double ?? 0.65
        self.learnEnabled = defaults.object(forKey: Key.learnEnabled) as? Bool ?? true
        self.candidateFontSize = defaults.object(forKey: Key.candidateFontSize) as? String ?? "standard"
        self.keyPreviewEnabled = defaults.object(forKey: Key.keyPreviewEnabled) as? Bool ?? true
        self.showEmojiKey = defaults.object(forKey: Key.showEmojiKey) as? Bool ?? true
        self.spacePunctKey = defaults.object(forKey: Key.spacePunctKey) as? String ?? "off"
        self.doubleSpacePeriodEnabled = defaults.object(forKey: Key.doubleSpacePeriodEnabled) as? Bool ?? true
        self.autoCloseBracketsEnabled = defaults.object(forKey: Key.autoCloseBracketsEnabled) as? Bool ?? false
        self.swipeUpDigitsEnabled = defaults.object(forKey: Key.swipeUpDigitsEnabled) as? Bool ?? false
        self.longPressSpaceCursorEnabled = defaults.object(forKey: Key.longPressSpaceCursorEnabled) as? Bool ?? false
        self.backspaceSwipeHapticEnabled = defaults.object(forKey: Key.backspaceSwipeHapticEnabled) as? Bool ?? true
        self.neighborCorrectionEnabled = defaults.object(forKey: Key.neighborCorrectionEnabled) as? Bool ?? true
        self.dateShortcutsEnabled = defaults.object(forKey: Key.dateShortcutsEnabled) as? Bool ?? true
        self.emojiSuggestionsEnabled = defaults.object(forKey: Key.emojiSuggestionsEnabled) as? Bool ?? true
        self.theme = defaults.object(forKey: Key.theme) as? String ?? "glass"
        self.voiceEnabled = defaults.object(forKey: Key.voiceEnabled) as? Bool ?? false
    }

    // MARK: - 模糊音分组

    func isFuzzyGroupEnabled(_ group: FuzzyGroup) -> Bool {
        fuzzyGroups.contains(group.rawValue)
    }

    func setFuzzyGroup(_ group: FuzzyGroup, enabled: Bool) {
        if enabled {
            if !fuzzyGroups.contains(group.rawValue) {
                fuzzyGroups.append(group.rawValue)
            }
        } else {
            fuzzyGroups.removeAll { $0 == group.rawValue }
        }
    }
}

/// 引擎 FuzzyGroup 的界面扩展：rawValue 即存进 UserDefaults 的字符串，与键盘扩展共用。
/// 注意：FuzzyGroup 本体在引擎里（Engine/Sources/XieJianEngine/Settings.swift），
/// 这里只补主 App 界面要用的 label / Identifiable，别再单独定义一个同名枚举
/// （编译会报 ambiguous for type lookup，见 §3-19）。
extension FuzzyGroup: Identifiable {
    public var id: String { rawValue }

    /// 展示用中文标签。
    var label: String {
        switch self {
        case .zhZ: return "zh / z"
        case .chC: return "ch / c"
        case .shS: return "sh / s"
        case .nL: return "n / l"
        case .angAn: return "ang / an"
        case .engEn: return "eng / en"
        case .ingIn: return "ing / in"
        case .hF: return "h / f"
        case .rL: return "r / l"
        }
    }
}

// MARK: - App Group 共享容器

extension FileManager {
    /// App Group 共享容器目录；拿不到（自签描述文件缺 group 时）返回 nil。
    static var xieJianSharedContainer: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SettingsStore.appGroupID)
    }
}

// MARK: - 键盘启用状态（体验台 / 手感设置 / 词库数据共用）

extension SettingsStore {
    /// 读键盘写的心跳文件 heartbeat.json：added = 键盘已添加过，
    /// fullAccess = 完全访问状态。读不到 = 尚未添加。
    static func keyboardStatus() -> (added: Bool, fullAccess: Bool) {
        guard let container = FileManager.xieJianSharedContainer,
              let data = try? Data(contentsOf: container.appendingPathComponent("heartbeat.json")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return (false, false)
        }
        return (true, root["hasFullAccess"] as? Bool ?? false)
    }

    /// 共享容器里 user-learning.json 的词条数（体验台“自学习”格 / 词库数据页用）。
    static func userWordCount() -> Int {
        guard let container = FileManager.xieJianSharedContainer,
              let data = try? Data(contentsOf: container.appendingPathComponent("user-learning.json")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let words = root["words"] as? [[String: Any]]
        else {
            return 0
        }
        return words.count
    }

    /// 共享容器里 shortcuts.json 的短语条数（词库数据页用）。
    static func shortcutCount() -> Int {
        guard let container = FileManager.xieJianSharedContainer,
              let data = try? Data(contentsOf: container.appendingPathComponent("shortcuts.json")),
              let entries = try? JSONDecoder().decode([ShortcutEntry].self, from: data)
        else {
            return 0
        }
        return entries.count
    }
}
