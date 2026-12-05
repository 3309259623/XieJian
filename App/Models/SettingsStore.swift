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
        static let learnEnabled = "learnEnabled"
        static let theme = "theme"
        static let voiceEnabled = "voiceEnabled"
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
    @Published var learnEnabled: Bool {
        didSet { defaults.set(learnEnabled, forKey: Key.learnEnabled) }
    }
    /// "dark" / "light"，默认 "dark"。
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
        self.learnEnabled = defaults.object(forKey: Key.learnEnabled) as? Bool ?? true
        self.theme = defaults.object(forKey: Key.theme) as? String ?? "dark"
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

/// 模糊音分组。rawValue 即存进 UserDefaults 的字符串，与键盘扩展共用。
enum FuzzyGroup: String, CaseIterable, Identifiable {
    case zhZ, chC, shS, nL, angAn, engEn, ingIn
    case hF, rL

    var id: String { rawValue }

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

    /// 默认开的组；h/f、r/l 地区性强，默认关。
    var defaultEnabled: Bool {
        switch self {
        case .hF, .rL: return false
        default: return true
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
