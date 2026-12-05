import Foundation

/// 一次切分结果。
struct Segmentation {
    /// 音节 ID 列表（与 Dictionary.syllables 下标一致）。
    let syllables: [Int]
    /// 不完整末音节（如输入 "zhongg" 的 "g"），没有时为 nil。
    let incompleteTail: String?
    /// 切分分数：音节越少分越高（-0.1 × 音节数），同音节数时覆盖字母越多
    /// 分越高（+0.01 × 已覆盖字母数，即偏向长音节），带不完整尾巴再 -0.12。
    /// 尾巴必须比补一个完整音节更贵（最贵的完整音节是 1 字母音节，-0.09），
    /// 否则不完整切分会排在完整切分前面：0.1.0 里尾巴只 -0.05，"xiejian" 的
    /// [xie]+尾巴"jian"（-0.12）压过了 [xie, jian]（-0.13），精确词的切分
    /// 不是首选。
    /// 覆盖项很关键：同轮次、同音节数的切法很多（beam 宽只有 8），没有它
    /// 正确的切法可能因生成顺序靠后被截掉（例如 "xiejianshurufa" 的
    /// [xie, jian, shu, ru] 会被 [xi, e, ji, a] 这类短音节切法挤出去）。
    /// 词频排序在候选生成阶段做，切分只负责保留合理的切法。
    let score: Float
}

/// 拼音切分：把按键输入切成音节序列。
///
/// - 支持 `'` 隔音符：`'` 前后必须在音节边界断开。
/// - 支持不完整末音节：输入尾巴是某个音节的前缀时（如 "zhongg" 的 "g"），
///   保留为 incompleteTail，候选生成时再展开为所有以它开头的音节。
/// - Beam 搜索：每步保留分数最高的 8 条路径；分数只看音节数（音节越少越优），
///   不查词典。词频和自学习在候选排序阶段起作用，因此切分不需要耦合词典。
///   （DESIGN.md §4.2 建议的“词典概率打分”是优化项，留待第二阶段评估。）
struct SegmentationEngine {
    private let syllableID: [String: Int]
    private let allSyllables: [String]
    /// 全部音节的所有真前缀（如 "zhong" → "z" "zh" "zho" "zhon"）。
    /// 用于 O(1) 判断输入尾巴是不是某个音节的开头。
    private let syllablePrefixes: Set<String>

    private static let maxBeamWidth = 8
    private static let maxSyllableLength = 6

    init(syllableID: [String: Int], allSyllables: [String]) {
        self.syllableID = syllableID
        self.allSyllables = allSyllables
        var prefixes = Set<String>()
        for syllable in allSyllables {
            var current = ""
            for ch in syllable.dropLast() {
                current.append(ch)
                prefixes.insert(current)
            }
        }
        self.syllablePrefixes = prefixes
    }

    /// 切分完整输入（可含 `'`）。返回按分数降序的切分，最多 8 条。
    func segment(_ input: String) -> [Segmentation] {
        let parts = input.split(separator: "'", omittingEmptySubsequences: false)
        var combined: [Segmentation] = [Segmentation(syllables: [], incompleteTail: nil, score: 0)]
        for (index, part) in parts.enumerated() {
            let isLast = index == parts.count - 1
            let partSegs = segmentPart(String(part), allowIncompleteTail: isLast)
            var next: [Segmentation] = []
            for base in combined {
                for seg in partSegs {
                    next.append(Segmentation(
                        syllables: base.syllables + seg.syllables,
                        incompleteTail: seg.incompleteTail,
                        score: base.score + seg.score
                    ))
                }
            }
            next.sort { $0.score > $1.score }
            combined = Array(next.prefix(Self.maxBeamWidth))
        }
        return combined
    }

    /// 以此前缀开头的所有音节（用于展开不完整末音节），按字母序。
    func syllables(withPrefix prefix: String) -> [String] {
        allSyllables.filter { $0.hasPrefix(prefix) }
    }

    // MARK: - 单段切分（不含 `'`)

    private struct BeamEntry {
        var pos: Int
        var seq: [Int]
        var score: Float
        var tail: String?
    }

    private func segmentPart(_ part: String, allowIncompleteTail: Bool) -> [Segmentation] {
        let chars = Array(part)
        guard !chars.isEmpty else {
            return [Segmentation(syllables: [], incompleteTail: nil, score: 0)]
        }
        var beam: [BeamEntry] = [BeamEntry(pos: 0, seq: [], score: 0, tail: nil)]
        var results: [BeamEntry] = []
        // 每轮至少有一个 entry 的 pos 前进或终结，因此循环必定结束。
        while !beam.isEmpty {
            var next: [BeamEntry] = []
            for entry in beam {
                if entry.tail != nil || entry.pos == chars.count {
                    results.append(entry)
                    continue
                }
                let remaining = String(chars[entry.pos...])
                let maxLen = min(Self.maxSyllableLength, chars.count - entry.pos)
                for len in 1...maxLen {
                    let sub = String(chars[entry.pos..<(entry.pos + len)])
                    if let id = syllableID[sub] {
                        // 多一个音节 -0.1，但覆盖了 len 个字母 +0.01 × len。
                        next.append(BeamEntry(
                            pos: entry.pos + len,
                            seq: entry.seq + [id],
                            score: entry.score + 0.01 * Float(len) - 0.1,
                            tail: nil
                        ))
                    }
                }
                // 尾巴本身也是音节开头时，保留“不完整末音节”这条路。
                // （即使它同时是个完整音节，例如 "gu" 既是音节又是 "guo" 的开头，
                // 两条路都要留，候选生成时会分别展开。）
                // 尾巴惩罚 -0.12：必须比补一个完整音节贵（见本文件顶部注释），
                // 否则不完整切分会排在完整切分前面。
                if allowIncompleteTail, syllablePrefixes.contains(remaining) {
                    next.append(BeamEntry(
                        pos: entry.pos,
                        seq: entry.seq,
                        score: entry.score - 0.12,
                        tail: remaining
                    ))
                }
            }
            // 去重（同一 seq + tail 只留一条，分数相同）并按分数截断到 beam 宽。
            var seen = Set<String>()
            var deduped: [BeamEntry] = []
            for entry in next {
                let key = entry.seq.map(String.init).joined(separator: ",") + "|" + (entry.tail ?? "")
                if seen.insert(key).inserted {
                    deduped.append(entry)
                }
            }
            deduped.sort { $0.score > $1.score }
            beam = Array(deduped.prefix(Self.maxBeamWidth))
        }
        var segmentations = results.map {
            Segmentation(syllables: $0.seq, incompleteTail: $0.tail, score: $0.score)
        }
        segmentations.sort { $0.score > $1.score }
        return Array(segmentations.prefix(Self.maxBeamWidth))
    }
}
