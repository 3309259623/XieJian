import Foundation

/// 自学习数据：用户选过的词（按词计次）和二元词组（前词 → 后词）。
///
/// 存储在 App Group 共享容器的 `user-learning.json` 里，主 App 和键盘扩展共用。
/// `directory == nil` 时只放内存（没有 Full Access 时的退路），不写文件。
/// 文件很小（上限 500 词 / 1000 二元组），读写同步做即可，不用后台队列。
///
/// 文件格式（与主 App 的 UserWordsView 共用同一份约定）：
/// `{"words": [{"text": String, "syllables": [String], "count": Int,
///   "lastUsed": ISO8601}], "bigrams": [{"prev": String, "next": String,
///   "count": Int, "lastUsed": ISO8601}]}`。
/// 注意：lastUsed 必须是 ISO8601 字符串，不能是数字时间戳——主 App 读写这
/// 个文件时按字符串解析；写成数字会导致主 App 改写后引擎再读时解码失败、
/// 学习数据整份丢失。
struct LearnedWord: Codable {
    var text: String
    var syllables: [String]
    var count: Int
    /// ISO8601（UTC，带毫秒，如 2026-12-06T03:40:00.123Z）。格式统一时
    /// 字符串比较即时间比较，剪枝排序可直接用它。
    var lastUsed: String
}

struct BigramEntry: Codable {
    var prev: String
    var next: String
    var count: Int
    var lastUsed: String
}

private struct LearningData: Codable {
    var words: [LearnedWord] = []
    var bigrams: [BigramEntry] = []
}

final class UserLearning {
    private let fileURL: URL?
    private var data = LearningData()

    private static let maxWords = 500
    private static let maxBigrams = 1000
    private static let fileName = "user-learning.json"

    /// 统一的 ISO8601 格式（UTC，带毫秒），与主 App 的 ISO8601Date.string 一致。
    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func nowString() -> String {
        isoFormatter.string(from: Date())
    }

    init(directory: URL?) {
        if let directory {
            self.fileURL = directory.appendingPathComponent(Self.fileName)
            load()
        } else {
            self.fileURL = nil
        }
    }

    // MARK: - 记录

    /// 用户确认了一个候选词。
    func record(word: String, syllables: [String], previousWord: String?) {
        let now = Self.nowString()
        if let index = data.words.firstIndex(where: { $0.text == word }) {
            data.words[index].count += 1
            data.words[index].lastUsed = now
            data.words[index].syllables = syllables
        } else {
            data.words.append(LearnedWord(text: word, syllables: syllables, count: 1, lastUsed: now))
        }
        if let prev = previousWord, !prev.isEmpty {
            if let index = data.bigrams.firstIndex(where: { $0.prev == prev && $0.next == word }) {
                data.bigrams[index].count += 1
                data.bigrams[index].lastUsed = now
            } else {
                data.bigrams.append(BigramEntry(prev: prev, next: word, count: 1, lastUsed: now))
            }
        }
        pruneIfNeeded()
        save()
    }

    /// 与该音节序列完全匹配的用户词（主 App 里新增的自造词，或以前选过的词），
    /// 按次数降序。引擎查候选时用它把词典里没有的自造词也找出来
    /// （只按音节精确匹配，不做模糊/简拼展开）。
    func words(for syllables: [String]) -> [LearnedWord] {
        data.words.filter { $0.syllables == syllables }
            .sorted { $0.count > $1.count }
    }

    /// 词的自学习加分：log(count + 1) × 0.5，上限 2.0。没学过返回 0。
    func bonus(for word: String) -> Float {
        guard let entry = data.words.first(where: { $0.text == word }) else {
            return 0
        }
        return min(Float(log(Double(entry.count) + 1.0)) * 0.5, 2.0)
    }

    /// 二元组加分：前词 → 后词出现过就 +0.3，否则 0。
    func bigramBonus(prev: String?, next: String) -> Float {
        guard let prev, !prev.isEmpty else { return 0 }
        return data.bigrams.contains { $0.prev == prev && $0.next == next } ? 0.3 : 0
    }

    /// 清空全部自学习数据（含文件）。
    func clear() {
        data = LearningData()
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    /// 删掉一个已学/自造的词（长按候选删词用），连同以它为后词的二元组一起删。
    func remove(word: String) {
        data.words.removeAll { $0.text == word }
        data.bigrams.removeAll { $0.next == word }
        save()
    }

    /// 学习数据里有没有这个词（长按候选删词前先判断）。
    func contains(word: String) -> Bool {
        data.words.contains { $0.text == word }
    }

    /// 从磁盘重读（主 App 改了 user-learning.json 后，键盘下次出现时调用）。
    func reload() {
        load()
    }

    // MARK: - 持久化

    private func pruneIfNeeded() {
        if data.words.count > Self.maxWords {
            data.words.sort { $0.lastUsed > $1.lastUsed }
            data.words = Array(data.words.prefix(Self.maxWords))
        }
        if data.bigrams.count > Self.maxBigrams {
            data.bigrams.sort { $0.lastUsed > $1.lastUsed }
            data.bigrams = Array(data.bigrams.prefix(Self.maxBigrams))
        }
    }

    private func load() {
        guard let fileURL,
              let raw = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(LearningData.self, from: raw)
        else {
            return
        }
        data = decoded
    }

    private func save() {
        guard let fileURL else { return }
        guard let raw = try? JSONEncoder().encode(data) else { return }
        try? raw.write(to: fileURL, options: [.atomic])
    }
}

/// 自定义快捷短语：用户在主 App 里设的“简码 → 短语”（如 `dz` → 家里地址）。
///
/// 存储在 App Group 共享容器的 `shortcuts.json` 里，主 App 写、引擎读：
/// `[{"code": String, "phrase": String}]`。引擎只按简码精确匹配（不区分
/// 大小写），不做模糊/简拼展开；简码与日期快捷（rq/sj/xq）冲突时，
/// 用户的快捷短语优先。
struct ShortcutEntry: Codable {
    var code: String
    var phrase: String
}

final class UserShortcuts {
    private let fileURL: URL?
    private var entries: [ShortcutEntry] = []

    private static let fileName = "shortcuts.json"

    init(directory: URL?) {
        if let directory {
            self.fileURL = directory.appendingPathComponent(Self.fileName)
            load()
        } else {
            self.fileURL = nil
        }
    }

    /// 简码精确匹配到的短语，没有返回 nil。
    func phrase(for code: String) -> String? {
        entries.first { $0.code.lowercased() == code.lowercased() }?.phrase
    }

    /// 从磁盘重读（主 App 改了 shortcuts.json 后，键盘下次出现时调用）。
    func reload() {
        load()
    }

    private func load() {
        entries = []
        guard let fileURL,
              let raw = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([ShortcutEntry].self, from: raw)
        else {
            return
        }
        entries = decoded
    }
}
