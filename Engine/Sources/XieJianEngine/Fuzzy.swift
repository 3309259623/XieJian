import Foundation

/// 模糊音展开：把一个音节按启用的分组映射为候选音节。
///
/// 规则与 DESIGN.md §4.4 一致：
/// - 声母组：zh/z、ch/c、sh/s、n/l、h/f（默认关）、r/l（默认关）
/// - 韵母组：ang/an、eng/en、ing/in
/// - 每组最多应用一次；组合应用时逐组扩展（例如 zh + ang 同时开时 "zhang" 也会展开出 "zhan"）
/// - 展开结果必须在音节表里（查 syllableID）才有效，例如 "ng" → "lg" 不是合法音节，直接丢弃
enum Fuzzy {
    /// 返回该音节在启用分组下的全部变体（含自身）。结果不保证顺序。
    static func variants(
        of syllable: String,
        enabledGroups: Set<FuzzyGroup>,
        syllableID: [String: Int]
    ) -> [String] {
        guard !enabledGroups.isEmpty else { return [syllable] }
        var result: Set<String> = [syllable]
        for group in enabledGroups {
            var additions: [String] = []
            for current in result {
                if let alt = counterpart(of: current, for: group),
                   syllableID[alt] != nil {
                    additions.append(alt)
                }
            }
            for alt in additions {
                result.insert(alt)
            }
        }
        return Array(result)
    }

    /// 单个分组的对向音节；不匹配返回 nil。
    static func counterpart(of syllable: String, for group: FuzzyGroup) -> String? {
        switch group {
        case .zhZ:
            return swapPrefix(syllable, "zh", "z")
        case .chC:
            return swapPrefix(syllable, "ch", "c")
        case .shS:
            return swapPrefix(syllable, "sh", "s")
        case .nL:
            return swapPrefix(syllable, "n", "l")
        case .hF:
            return swapPrefix(syllable, "h", "f")
        case .rL:
            return swapPrefix(syllable, "r", "l")
        case .angAn:
            return swapSuffix(syllable, "ang", "an")
        case .engEn:
            return swapSuffix(syllable, "eng", "en")
        case .ingIn:
            return swapSuffix(syllable, "ing", "in")
        }
    }

    /// 声母对换：以 a 开头换成 b，以 b 开头换成 a。先判长的（zh 优先于 z）。
    private static func swapPrefix(_ syllable: String, _ a: String, _ b: String) -> String? {
        if syllable.hasPrefix(a) {
            return b + syllable.dropFirst(a.count)
        }
        if syllable.hasPrefix(b) {
            return a + syllable.dropFirst(b.count)
        }
        return nil
    }

    /// 韵母对换：以 ang 结尾去掉 g，以 an 结尾加 g。
    private static func swapSuffix(_ syllable: String, _ long: String, _ short: String) -> String? {
        if syllable.hasSuffix(long) {
            return String(syllable.dropLast(long.count - short.count))
        }
        if syllable.hasSuffix(short) {
            return syllable + String(long.dropFirst(short.count))
        }
        return nil
    }

    /// 把一个音节序列展开为全部模糊变体序列（笛卡尔积），上限 `limit` 条。
    /// 原序列本身不包含在结果里（精确匹配另外处理）。
    static func variantSequences(
        of sequence: [String],
        enabledGroups: Set<FuzzyGroup>,
        syllableID: [String: Int],
        limit: Int = 32
    ) -> [[String]] {
        guard !enabledGroups.isEmpty else { return [] }
        var partials: [[String]] = [[]]
        for syllable in sequence {
            let options = variants(of: syllable, enabledGroups: enabledGroups, syllableID: syllableID)
            var next: [[String]] = []
            next.reserveCapacity(min(partials.count * options.count, limit))
            for partial in partials {
                for option in options {
                    next.append(partial + [option])
                    if next.count >= limit {
                        break
                    }
                }
                if next.count >= limit {
                    break
                }
            }
            partials = next
        }
        return partials.filter { $0 != sequence }
    }
}
