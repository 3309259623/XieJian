import Foundation

/// 模糊音分组。rawValue 与主 App / 键盘扩展共用的设置键保持一致。
public enum FuzzyGroup: String, CaseIterable, Codable, Sendable {
    /// zh <-> z
    case zhZ
    /// ch <-> c
    case chC
    /// sh <-> s
    case shS
    /// n <-> l
    case nL
    /// ang <-> an
    case angAn
    /// eng <-> en
    case engEn
    /// ing <-> in
    case ingIn
    /// h <-> f（地区性强，默认关）
    case hF
    /// r <-> l（地区性强，默认关）
    case rL
}

/// 引擎设置。默认值与主 App 的 SettingsStore、键盘扩展的设置读取保持一致。
public struct EngineSettings: Sendable {
    public var fuzzyEnabled: Bool = true
    /// 默认开的模糊音组：zh/z、ch/c、sh/s、n/l、ang/an、eng/en、ing/in
    public var fuzzyGroups: Set<FuzzyGroup> = [.zhZ, .chC, .shS, .nL, .angAn, .engEn, .ingIn]
    public var jianpinEnabled: Bool = true
    /// 候选返回上限（候选栏默认只显示前 5-6 个，展开后最多到这个数）
    public var maxCandidates: Int = 50
    public var learnEnabled: Bool = true

    public init() {}

    public init(
        fuzzyEnabled: Bool = true,
        fuzzyGroups: Set<FuzzyGroup> = [.zhZ, .chC, .shS, .nL, .angAn, .engEn, .ingIn],
        jianpinEnabled: Bool = true,
        maxCandidates: Int = 50,
        learnEnabled: Bool = true
    ) {
        self.fuzzyEnabled = fuzzyEnabled
        self.fuzzyGroups = fuzzyGroups
        self.jianpinEnabled = jianpinEnabled
        self.maxCandidates = maxCandidates
        self.learnEnabled = learnEnabled
    }
}
