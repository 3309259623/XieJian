import Foundation

/// 一个候选词。
public struct Candidate: Equatable, Sendable {
    /// 候选文本，如 "中国"。
    public let text: String
    /// 对应的音节，如 ["zhong", "guo"]。
    public let syllables: [String]
    /// 是否来自模糊音展开。
    public let isFuzzy: Bool
    /// 是否来自简拼展开。
    public let isJianpin: Bool
    /// 综合分数（越高越靠前），仅用于排序，不对外展示。
    public let score: Float
}

/// 拼音引擎：切分 → 查词 → 模糊/简拼展开 → 排序。
///
/// 调用方（键盘扩展）在主线程使用，因此整个类标 `@MainActor`；
/// 内部没有跨线程共享的可变状态。词典文件用 mmap 映射，不 whole-load。
@MainActor
public final class PinyinEngine {
    private let dictionary: Dictionary
    private let segmentation: SegmentationEngine
    private var settings: EngineSettings
    private let learning: UserLearning
    /// 各音节作为序列首音节时的词条总数（简拼/尾巴展开时按它排序，初始化时算一次）。
    private let firstSyllableWordCounts: [Int: Int]
    /// 最近一次 commit 的词，用于二元组加分（见 candidates(for:) 的说明）。
    private var lastCommittedWord: String?

    private static let maxFuzzyVariants = 32
    private static let maxJianpinSequences = 256
    private static let maxTailCompletions = 16
    private static let fuzzyPenalty: Float = -0.5
    private static let jianpinPenalty: Float = -0.3
    private static let tailPenalty: Float = -0.15

    /// - Parameters:
    ///   - dictionaryURL: 词典二进制文件（随 App 下发的 `dict.bin`）。
    ///   - userDataDirectory: 自学习数据的存放目录（App Group 共享容器）。
    ///     传 nil 时自学习只放内存，不落盘。
    ///   - settings: 初始设置，之后可用 `updateSettings(_:)` 修改。
    public init(dictionaryURL: URL, userDataDirectory: URL?, settings: EngineSettings) throws {
        self.dictionary = try Dictionary(url: dictionaryURL)
        self.settings = settings
        self.segmentation = SegmentationEngine(syllableID: syllableID, allSyllables: allSyllables)
        self.learning = UserLearning(directory: userDataDirectory)
        self.firstSyllableWordCounts = dictionary.firstSyllableWordCounts()
    }

    /// 词典基本信息。
    public var dictionaryInfo: DictionaryInfo {
        dictionary.info
    }

    /// 更新设置（模糊音开关/分组、简拼开关、候选上限、自学习开关）。
    public func updateSettings(_ settings: EngineSettings) {
        self.settings = settings
    }

    /// 清空全部自学习数据（含文件和最近提交词记录）。
    public func clearUserData() {
        learning.clear()
        lastCommittedWord = nil
    }

    // MARK: - 候选查询

    /// 返回当前输入的候选词，按分数降序，最多 `settings.maxCandidates` 条。
    ///
    /// 流程：输入 → 切分（Beam，见 Segmentation）→ 每条切分查词 →
    /// 模糊音展开（已开的分组）/ 不完整末音节展开 → 简拼展开（2–6 字母、无 `'`）→
    /// 合并去重（同一文本只留最高分）→ 排序。
    ///
    /// 排序分数 = 词频(logFreq) + 长度加权 + 自学习加分 + 二元组加分 − 展开惩罚。
    /// 二元组加分以前词为条件：以前词取最近一次 commit 的词（正常打字流程里它就是
    /// 光标前的词）；如果用户移动了光标，加分可能不准，但只影响排序，不影响正确性。
    public func candidates(for input: String) -> [Candidate] {
        let normalized = input.lowercased().trimmingCharacters(in: .whitespaces)
        guard !normalized.isEmpty,
              normalized.allSatisfy({ $0.isLowercaseLetter || $0 == "'" })
        else {
            return []
        }
        var scored: [String: Candidate] = [:]
        /// 自学习加分与二元组加分只在 learnEnabled 开时才算（关了自学习，
        /// 之前学的数据不参与排序；主 App 里新增的自造词不受此限，
        /// 见 addLearnedWords）。
        func learnBonus(for text: String) -> Float {
            settings.learnEnabled ? learning.bonus(for: text) : 0
        }
        func bigramBonus(for text: String) -> Float {
            settings.learnEnabled
                ? learning.bigramBonus(prev: lastCommittedWord, next: text) : 0
        }
        func add(words: [WordEntry], syllables: [String], isFuzzy: Bool, isJianpin: Bool, penalty: Float) {
            for word in words {
                let lengthBonus = min(0.12 * Float(max(word.text.count - 1, 0)), 0.6)
                let score = word.logFreq + lengthBonus
                    + learnBonus(for: word.text)
                    + bigramBonus(for: word.text)
                    + penalty
                if let existing = scored[word.text], existing.score >= score {
                    continue
                }
                scored[word.text] = Candidate(
                    text: word.text,
                    syllables: syllables,
                    isFuzzy: isFuzzy,
                    isJianpin: isJianpin,
                    score: score
                )
            }
        }
        /// 用户词（主 App 里新增的自造词，或以前选过的词）按音节精确匹配后
        /// 也作为候选——词典里没有的自造词只有这条路能出来。
        /// 自造词没有词典词频，基准分 -3.0（相当于一个常用词），再叠加
        /// 长度加权与自学习加分。
        func addLearnedWords(for syllables: [String], penalty: Float) {
            for learned in learning.words(for: syllables) {
                let lengthBonus = min(0.12 * Float(max(learned.text.count - 1, 0)), 0.6)
                let score = -3.0 + lengthBonus
                    + learnBonus(for: learned.text)
                    + bigramBonus(for: learned.text)
                    + penalty
                if let existing = scored[learned.text], existing.score >= score {
                    continue
                }
                scored[learned.text] = Candidate(
                    text: learned.text,
                    syllables: syllables,
                    isFuzzy: false,
                    isJianpin: false,
                    score: score
                )
            }
        }

        let segmentations = segmentation.segment(normalized)
        for seg in segmentations {
            let seqSyllables = seg.syllables.map { allSyllables[$0] }
            // 1) 精确匹配：只有切分完整（没有不完整末音节）时才查。
            //    带尾巴的切分只做尾巴展开——它的部分音节序列不是用户输完的输入，
            //    查出来会把单字（如 "xi'an" 的 系/西）排到完整词（西安）前面。
            if seg.incompleteTail == nil {
                add(
                    words: dictionary.words(for: seg.syllables),
                    syllables: seqSyllables,
                    isFuzzy: false,
                    isJianpin: false,
                    penalty: 0
                )
                // 用户词（自造词 / 学过的词）按同一音节序列精确匹配。
                addLearnedWords(for: seqSyllables, penalty: 0)
            }
            // 2) 不完整末音节展开：尾巴补全为高频音节（按首音节词条数排序，取前 16）。
            if let tail = seg.incompleteTail {
                let completions = syllables(withPrefix: tail)
                    .sorted { firstSyllableWordCounts[syllableID[$0] ?? -1] ?? 0 > firstSyllableWordCounts[syllableID[$1] ?? -1] ?? 0 }
                    .prefix(Self.maxTailCompletions)
                for completion in completions {
                    guard let id = syllableID[completion] else { continue }
                    add(
                        words: dictionary.words(for: seg.syllables + [id]),
                        syllables: seqSyllables + [completion],
                        isFuzzy: false,
                        isJianpin: false,
                        penalty: Self.tailPenalty
                    )
                }
            }
            // 3) 模糊音展开（仅当切分完整、模糊音开启且有启用的分组）。
            if settings.fuzzyEnabled, !settings.fuzzyGroups.isEmpty, seg.incompleteTail == nil {
                let variants = Fuzzy.variantSequences(
                    of: seqSyllables,
                    enabledGroups: settings.fuzzyGroups,
                    syllableID: syllableID,
                    limit: Self.maxFuzzyVariants
                )
                for variant in variants {
                    let ids = variant.compactMap { syllableID[$0] }
                    guard ids.count == variant.count else { continue }
                    add(
                        words: dictionary.words(for: ids),
                        syllables: variant,
                        isFuzzy: true,
                        isJianpin: false,
                        penalty: Self.fuzzyPenalty
                    )
                }
            }
        }

        // 4) 简拼：2–6 个字母、无 `'`，每字母展开为以它开头的音节。
        if settings.jianpinEnabled,
           !normalized.contains("'"),
           normalized.count >= 2, normalized.count <= 6,
           normalized.allSatisfy({ $0.isLowercaseLetter })
        {
            for sequence in jianpinSequences(for: normalized) {
                let ids = sequence.compactMap { syllableID[$0] }
                guard ids.count == sequence.count, ids.count >= 2 else { continue }
                add(
                    words: dictionary.words(for: ids),
                    syllables: sequence,
                    isFuzzy: false,
                    isJianpin: true,
                    penalty: Self.jianpinPenalty
                )
            }
        }

        var result = Array(scored.values)
        result.sort { $0.score > $1.score }
        return Array(result.prefix(max(settings.maxCandidates, 1)))
    }

    // MARK: - 提交（自学习）

    /// 用户确认了一个候选词：记录自学习（词 + 二元组）。
    /// - Parameters:
    ///   - candidate: 用户选的候选词。
    ///   - precedingText: 光标前的文本（用于取前词记二元组），没有时传 nil。
    public func commit(candidate: Candidate, precedingText: String?) {
        guard settings.learnEnabled else {
            lastCommittedWord = candidate.text
            return
        }
        learning.record(
            word: candidate.text,
            syllables: candidate.syllables,
            previousWord: lastWord(in: precedingText)
        )
        lastCommittedWord = candidate.text
    }

    /// 取文本末尾连续的汉字（最多 8 个），作为二元组的前词。
    private func lastWord(in text: String?) -> String? {
        guard let text else { return nil }
        var chars: [Character] = []
        for ch in text.reversed() {
            guard ch.isCJK else { break }
            chars.append(ch)
            if chars.count >= 8 { break }
        }
        guard !chars.isEmpty else { return nil }
        return String(chars.reversed())
    }

    // MARK: - 简拼

    /// 简拼展开：每字母 → 以它开头的音节（按首音节词条数降序），笛卡尔积，上限 256 条。
    private func jianpinSequences(for input: String) -> [[String]] {
        var partials: [[String]] = [[]]
        for letter in input {
            let options = syllables(withPrefix: String(letter))
                .sorted { firstSyllableWordCounts[syllableID[$0] ?? -1] ?? 0 > firstSyllableWordCounts[syllableID[$1] ?? -1] ?? 0 }
            var next: [[String]] = []
            for partial in partials {
                for option in options {
                    next.append(partial + [option])
                    if next.count >= Self.maxJianpinSequences {
                        break
                    }
                }
                if next.count >= Self.maxJianpinSequences {
                    break
                }
            }
            partials = next
            if partials.isEmpty {
                break
            }
        }
        return partials.filter { !$0.isEmpty }
    }
}

private extension Character {
    /// 是否为汉字（基本汉字 / 扩展 A / 扩展 B 起始区）。
    var isCJK: Bool {
        unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x3400 && scalar.value <= 0x4DBF)
                || (scalar.value >= 0x4E00 && scalar.value <= 0x9FFF)
                || (scalar.value >= 0x20000 && scalar.value <= 0x2A6DF)
        }
    }
}

private extension Character {
    /// 是否为小写 ASCII 字母。
    var isLowercaseLetter: Bool {
        ("a"..."z").contains(self)
    }
}
