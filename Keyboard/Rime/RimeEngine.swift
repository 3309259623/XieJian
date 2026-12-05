// RimeEngine.swift
// 写简 v0.3.0 — Rime 引擎封装（替换已废弃的自研 Swift 引擎）。
// 职责：
//   - init 里把 appex 内带的 RimeData（rime-ice 2026.06.30）拷进 App Group
//     共享容器（版本不对或缺失时重拷），再用 RimeBridge 初始化 librime；
//   - 对外只暴露控制器要用的接口（见下面的 final class RimeEngine）；
//   - Swift 层命中项（快捷短语 / 自造词 / 日期 / 表情）排在 Rime 候选前面，
//     邻键纠错只在 Rime 无候选时用 scratch session 补查，不污染主 session。
// 不做的事：不 import 任何 Engine 类型，不直接碰 librime C API 之外的东西。
// 键码是 X11 keysym（字母/数字即 ASCII，空格 0x20，BackSpace 0xff08），
// 由控制器按 RimeBridge 的约定传进来。

import Foundation

/// 一条候选。
struct RimeCandidateItem {
    /// 候选文本。
    let text: String
    /// Rime 给的注释（如词频/来源），Swift 层命中项为空。
    let comment: String
    /// 这条候选从哪来。
    let source: RimeCandidateSource
    /// 它在 Rime 候选列表里的下标（只有 .rime / .neighbor 有意义）。
    let rimeIndex: Int
    /// 邻键纠错的替换串（只有 .neighbor 有值，选词时先 SetInput 它）。
    let correctionInput: String?
}

/// 候选来源。
enum RimeCandidateSource {
    /// Rime 引擎给的候选。
    case rime
    /// shortcuts.json 里的用户快捷短语。
    case shortcut
    /// custom_phrase.txt 里的自造词。
    case userWord
    /// 日期 / 时间快捷候选。
    case date
    /// 表情联想。
    case emoji
    /// 邻键纠错补查到的候选。
    case neighbor
}

/// 快捷短语文件里的一条：[{"code", "phrase"}]。
private struct ShortcutEntry: Codable {
    var code: String
    var phrase: String
}

/// custom_phrase.txt 里的一条：词<Tab>编码[<Tab>权重]。
private struct UserWordEntry {
    var text: String
    var code: String
}

final class RimeEngine {

    // MARK: - 目录与会话

    private let sharedDir: URL
    private let userDir: URL
    /// shortcuts.json 的位置：App Group 共享容器根目录；没有共享容器时为 nil。
    private let shortcutsURL: URL?
    private var session: UInt = 0
    /// 邻键纠错专用的 scratch session，init 时多建一个，长期持有。
    private var scratchSession: UInt = 0

    private var shortcuts: [ShortcutEntry] = []
    private var userWords: [UserWordEntry] = []
    private var emojiSuggestionsEnabled = true

    /// 候选上限。
    var maxCandidates: Int = 50
    /// 自学习开关（关了就不调 SyncUserData）。
    var learnEnabled: Bool = true

    // MARK: - 初始化

    /// 数据准备 + 建会话 + 选 rime_ice 方案，任一步失败返回 nil。
    init?() {
        // Rime 数据在 appex 根目录（文件夹引用 RimeData）。
        guard let bundled = Bundle.main.url(forResource: "RimeData", withExtension: nil) else {
            return nil
        }
        let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.dev.xiejian.app.XieJian")
        let sharedDir: URL
        let userDir: URL
        let shortcutsURL: URL?
        if let container {
            // 有共享容器：数据放 container/RimeData，版本不对就重拷。
            let dest = container.appendingPathComponent("RimeData", isDirectory: true)
            let versionURL = dest.appendingPathComponent("rime-ice.version")
            let currentVersion = try? String(contentsOf: versionURL, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if currentVersion != "2026.06.30" {
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.copyItem(at: bundled, to: dest)
                } catch {
                    return nil
                }
            }
            sharedDir = dest
            userDir = dest
            shortcutsURL = container.appendingPathComponent("shortcuts.json")
        } else {
            // 没有共享容器：共享数据直接用 appex 里的，可写数据放扩展沙盒。
            guard let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask).first else {
                return nil
            }
            let rimeUserDir = appSupport.appendingPathComponent("RimeUser", isDirectory: true)
            do {
                try FileManager.default.createDirectory(
                    at: rimeUserDir, withIntermediateDirectories: true)
            } catch {
                return nil
            }
            sharedDir = bundled
            userDir = rimeUserDir
            shortcutsURL = nil
        }
        self.sharedDir = sharedDir
        self.userDir = userDir
        self.shortcutsURL = shortcutsURL

        reloadUserData()

        guard RimeBridgeInitialize(sharedDir.path, userDir.path) else {
            return nil
        }
        let main = RimeBridgeCreateSession()
        guard main != 0 else {
            RimeBridgeFinalize()
            return nil
        }
        let scratch = RimeBridgeCreateSession()
        guard scratch != 0 else {
            RimeBridgeDestroySession(main)
            RimeBridgeFinalize()
            return nil
        }
        guard RimeBridgeSelectSchema(main, "rime_ice"),
              RimeBridgeCurrentSchemaIs(main, "rime_ice") else {
            RimeBridgeDestroySession(main)
            RimeBridgeDestroySession(scratch)
            RimeBridgeFinalize()
            return nil
        }
        // scratch session 也用 rime_ice，否则邻键纠错查不到候选。
        _ = RimeBridgeSelectSchema(scratch, "rime_ice")
        self.session = main
        self.scratchSession = scratch
    }

    deinit {
        if session != 0 {
            RimeBridgeDestroySession(session)
        }
        if scratchSession != 0 {
            RimeBridgeDestroySession(scratchSession)
        }
        RimeBridgeFinalize()
    }

    // MARK: - 状态

    /// 是否正在输入。
    var isComposing: Bool {
        refresh()
        return RimeBridgeIsComposing()
    }

    /// 当前 preedit（每次访问前先 RefreshContext）。
    var preedit: String {
        refresh()
        return bridgeString(RimeBridgePreedit())
    }

    /// preedit 光标位置。
    var preeditCursor: Int {
        refresh()
        return Int(RimeBridgePreeditCursor())
    }

    /// 原始输入串里的光标位置。
    var caretPos: Int {
        guard session != 0 else { return 0 }
        return Int(RimeBridgeGetCaretPos(session))
    }

    /// 原始输入串。
    var inputText: String {
        guard session != 0 else { return "" }
        return bridgeString(RimeBridgeGetInput(session))
    }

    /// 当前候选：先放 Swift 层命中项，再放 Rime 候选，邻键纠错只在
    /// Rime 无候选时补一条；总数截到 maxCandidates。
    var candidates: [RimeCandidateItem] {
        guard session != 0 else { return [] }
        refresh()
        let input = inputText.lowercased()
        guard !input.isEmpty else { return [] }
        var result: [RimeCandidateItem] = []
        var seen = Set<String>()
        func addSwift(_ text: String, _ source: RimeCandidateSource) {
            guard !text.isEmpty, !seen.contains(text) else { return }
            seen.insert(text)
            result.append(RimeCandidateItem(
                text: text, comment: "", source: source,
                rimeIndex: -1, correctionInput: nil))
        }
        // Swift 层命中项：按输入串精确匹配，不区分大小写。
        if let phrase = shortcuts.first(where: { $0.code.lowercased() == input })?.phrase {
            addSwift(phrase, .shortcut)
        }
        for word in userWords where word.code.lowercased() == input {
            addSwift(word.text, .userWord)
        }
        for text in Self.dateCandidates(for: input) {
            addSwift(text, .date)
        }
        if let emoji = Self.emojiMap[input] {
            addSwift(emoji, .emoji)
        }
        // Rime 候选：comment 照抄；与 Swift 层命中项文本重复的去重（只留 Swift 层的）。
        let rimeCount = Int(RimeBridgeCandidateCount())
        for i in 0..<rimeCount {
            let text = bridgeString(RimeBridgeCandidateText(Int32(i)))
            guard !text.isEmpty, !seen.contains(text) else { continue }
            seen.insert(text)
            let comment = bridgeString(RimeBridgeCandidateComment(Int32(i)))
            result.append(RimeCandidateItem(
                text: text, comment: comment, source: .rime,
                rimeIndex: i, correctionInput: nil))
        }
        // 邻键纠错：仅当 Rime 候选数为 0 且输入长度 >= 2 时触发。
        if rimeCount == 0, input.count >= 2,
           let neighbor = neighborCandidate(for: input),
           !seen.contains(neighbor.text) {
            result.append(neighbor)
        }
        return Array(result.prefix(max(maxCandidates, 0)))
    }

    // MARK: - 输入与提交

    /// 把一个键送进 Rime（X11 keysym，mask 传 0）。
    func feedKey(_ keycode: Int) -> Bool {
        guard session != 0 else { return false }
        return RimeBridgeProcessKey(session, Int32(keycode), 0)
    }

    /// 提交首选：有输入但候选为空时返回 nil（由控制器处理原文上屏）。
    func commitFirst() -> String? {
        guard !inputText.isEmpty else { return nil }
        guard !candidates.isEmpty else { return nil }
        return selectCandidate(at: 0)
    }

    /// 选第 displayIndex 个候选，返回要上屏的文本。
    func selectCandidate(at displayIndex: Int) -> String? {
        let list = candidates
        guard displayIndex >= 0, displayIndex < list.count else { return nil }
        let item = list[displayIndex]
        switch item.source {
        case .rime:
            guard RimeBridgeSelectCandidate(session, UInt(item.rimeIndex)) else { return nil }
            return readCommitText()
        case .neighbor:
            // 先把纠错后的串设进主 session，再选第 0 个读提交。
            guard let correction = item.correctionInput else { return nil }
            guard RimeBridgeSetInput(session, correction) else { return nil }
            guard RimeBridgeSelectCandidate(session, 0) else { return nil }
            return readCommitText()
        case .shortcut, .userWord, .date, .emoji:
            clearComposition()
            return item.text
        }
    }

    /// 清空当前输入。
    func clearComposition() {
        guard session != 0 else { return }
        RimeBridgeClearComposition(session)
    }

    /// 退格：正在输入时发 BackSpace 返回 true，否则返回 false。
    func backspace() -> Bool {
        guard isComposing else { return false }
        return feedKey(0xff08)
    }

    /// 设置原始输入串里的光标位置。
    func setCaretPos(_ pos: Int) {
        guard session != 0 else { return }
        RimeBridgeSetCaretPos(session, max(pos, 0))
    }

    // MARK: - 设置与用户数据

    /// 应用设置：存自学习开关与候选上限，调模糊音，调 emoji 选项。
    func applySettings(fuzzyEnabled: Bool, fuzzyGroups: Set<String>,
                       emojiSuggestionsEnabled: Bool, learnEnabled: Bool,
                       maxCandidates: Int) {
        self.learnEnabled = learnEnabled
        self.maxCandidates = maxCandidates
        self.emojiSuggestionsEnabled = emojiSuggestionsEnabled
        setFuzzy(enabled: fuzzyEnabled, groups: fuzzyGroups)
        // setFuzzy 可能重建了 session，所以 emoji 选项要在它之后再设一次。
        RimeBridgeSetOption(session, "emoji", emojiSuggestionsEnabled)
    }

    /// 按 groups 开关 userDir/rime_ice.schema.yaml 里 speller/algebra 段
    /// 已知的 derive 规则：注释 / 取消注释对应行。
    /// 这个办法依赖 Rime 从 user 目录实时读 schema，若真机上改动不生效，
    /// 模糊音以出厂编入的 7 组默认规则为准。
    func setFuzzy(enabled: Bool, groups: Set<String>) {
        let schemaURL = userDir.appendingPathComponent("rime_ice.schema.yaml")
        guard let raw = try? String(contentsOf: schemaURL, encoding: .utf8) else {
            return
        }
        // zhZ / chC / shS 三组共用下面两条，任一开即启用这两条。
        let zhEnabled = enabled
            && (groups.contains("zhZ") || groups.contains("chC") || groups.contains("shS"))
        let rules: [(rule: String, on: Bool)] = [
            ("derive/^([zcs])h/$1/", zhEnabled),
            ("derive/^([zcs])([^h])/$1h$2/", zhEnabled),
            ("derive/^l/n/", enabled && groups.contains("nL")),
            ("derive/^n/l/", enabled && groups.contains("nL")),
            ("derive/^f/h/", enabled && groups.contains("hF")),
            ("derive/^h/f/", enabled && groups.contains("hF")),
            ("derive/^l/r/", enabled && groups.contains("rL")),
            ("derive/^r/l/", enabled && groups.contains("rL")),
            ("derive/ang$/an/", enabled && groups.contains("angAn")),
            ("derive/an$/ang/", enabled && groups.contains("angAn")),
            ("derive/eng$/en/", enabled && groups.contains("engEn")),
            ("derive/en$/eng/", enabled && groups.contains("engEn")),
            ("derive/in$/ing/", enabled && groups.contains("ingIn")),
            ("derive/ing$/in/", enabled && groups.contains("ingIn")),
        ]
        var lines = raw.components(separatedBy: "\n")
        var changed = false
        for index in lines.indices {
            let line = lines[index]
            guard let entry = rules.first(where: { line.contains($0.rule) }) else { continue }
            let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
            let rest = String(line.drop(while: { $0 == " " || $0 == "\t" }))
            if entry.on {
                // 取消注释："# - derive/..." → "- derive/..."。
                if rest.hasPrefix("#") {
                    var stripped = String(rest.dropFirst())
                    if stripped.hasPrefix(" ") {
                        stripped = String(stripped.dropFirst())
                    }
                    lines[index] = indent + stripped
                    changed = true
                }
            } else {
                // 注释掉："- derive/..." → "# - derive/..."。
                if !rest.hasPrefix("#") {
                    lines[index] = indent + "# " + rest
                    changed = true
                }
            }
        }
        guard changed else { return }
        let newContent = lines.joined(separator: "\n")
        guard (try? newContent.write(to: schemaURL, atomically: true, encoding: .utf8)) != nil else {
            return
        }
        // 改完文件后销毁并重建 session（重新 SelectSchema）。
        _ = rebuildSessions()
    }

    /// 重读 shortcuts.json + custom_phrase.txt。
    func reloadUserData() {
        loadShortcuts()
        loadUserWords()
    }

    /// 删候选：只对 source == .rime 的项调 BridgeDeleteCandidate，其余返回 false。
    func deleteCandidate(at displayIndex: Int) -> Bool {
        let list = candidates
        guard displayIndex >= 0, displayIndex < list.count else { return false }
        let item = list[displayIndex]
        guard item.source == .rime else { return false }
        return RimeBridgeDeleteCandidate(session, UInt(item.rimeIndex))
    }

    /// 同步用户数据；learnEnabled 关了就不调。
    func syncUserData() {
        guard learnEnabled else { return }
        _ = RimeBridgeSyncUserData()
    }

    // MARK: - 内部工具

    /// 读一次上下文快照进桥接的静态存储。
    private func refresh() {
        guard session != 0 else { return }
        _ = RimeBridgeRefreshContext(session, Int32(maxCandidates))
    }

    /// 桥接返回的 C 字符串转 Swift String（桥接永不返回 NULL，这里仍防一手）。
    private func bridgeString(_ pointer: UnsafePointer<CChar>?) -> String {
        guard let pointer else { return "" }
        return String(cString: pointer)
    }

    /// 选词后读提交文本；无提交返回 nil。
    private func readCommitText() -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        let ok = buffer.withUnsafeMutableBufferPointer { pointer in
            guard let baseAddress = pointer.baseAddress else { return false }
            return RimeBridgeGetCommitText(session, baseAddress, pointer.count)
        }
        guard ok else { return nil }
        return buffer.withUnsafeBufferPointer { pointer in
            guard let baseAddress = pointer.baseAddress else { return nil }
            let text = String(cString: baseAddress)
            return text.isEmpty ? nil : text
        }
    }

    /// 销毁并重建主 session 与 scratch session（重新 SelectSchema）。
    /// 新 session 建好并选上 rime_ice 后才换掉旧的，失败时保持旧 session 不变。
    private func rebuildSessions() -> Bool {
        let newMain = RimeBridgeCreateSession()
        guard newMain != 0,
              RimeBridgeSelectSchema(newMain, "rime_ice"),
              RimeBridgeCurrentSchemaIs(newMain, "rime_ice") else {
            if newMain != 0 {
                RimeBridgeDestroySession(newMain)
            }
            return false
        }
        let newScratch = RimeBridgeCreateSession()
        guard newScratch != 0 else {
            RimeBridgeDestroySession(newMain)
            return false
        }
        _ = RimeBridgeSelectSchema(newScratch, "rime_ice")
        let oldMain = session
        let oldScratch = scratchSession
        session = newMain
        scratchSession = newScratch
        if oldMain != 0 {
            RimeBridgeDestroySession(oldMain)
        }
        if oldScratch != 0 {
            RimeBridgeDestroySession(oldScratch)
        }
        // 新 session 的选项要重新设（emoji 是按 session 存的）。
        RimeBridgeSetOption(session, "emoji", emojiSuggestionsEnabled)
        return true
    }

    /// 从共享容器根目录读 shortcuts.json。
    private func loadShortcuts() {
        shortcuts = []
        guard let shortcutsURL,
              let data = try? Data(contentsOf: shortcutsURL),
              let decoded = try? JSONDecoder().decode([ShortcutEntry].self, from: data) else {
            return
        }
        shortcuts = decoded
    }

    /// 从 userDir 读 custom_phrase.txt：词<Tab>编码[<Tab>权重]，# 开头是注释。
    private func loadUserWords() {
        userWords = []
        let url = userDir.appendingPathComponent("custom_phrase.txt")
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return }
        for line in raw.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let parts = trimmed.components(separatedBy: "\t")
            guard parts.count >= 2 else { continue }
            let text = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let code = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !code.isEmpty else { continue }
            userWords.append(UserWordEntry(text: text, code: code))
        }
    }

    /// 邻键纠错：在 scratch session 上逐个试替换串，取第一个有候选的。
    /// scratch 的操作不污染主 session；结束时把主 session 的快照刷回来。
    private func neighborCandidate(for input: String) -> RimeCandidateItem? {
        guard scratchSession != 0 else { return nil }
        for substituted in Self.neighborSubstitutions(for: input) {
            guard RimeBridgeSetInput(scratchSession, substituted) else { continue }
            guard RimeBridgeRefreshContext(scratchSession, 1) else { continue }
            guard Int(RimeBridgeCandidateCount()) > 0 else { continue }
            let text = bridgeString(RimeBridgeCandidateText(0))
            refresh()
            guard !text.isEmpty else { continue }
            return RimeCandidateItem(
                text: text, comment: "", source: .neighbor,
                rimeIndex: 0, correctionInput: substituted)
        }
        refresh()
        return nil
    }

    // MARK: - 日期与时间快捷候选 / 表情联想 / 邻键纠错

    /// 日期与时间快捷候选：riqi/rq → 当天日期，shijian/sj → 当天时间，
    /// xingqi/xq → 当天星期。只在输入串精确等于这些简码/全拼时出。
    /// 写法照抄旧 PinyinEngine.dateCandidates。
    private static func dateCandidates(for input: String) -> [String] {
        let now = Date()
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "zh_CN")
        dateFormatter.timeZone = .current
        switch input {
        case "riqi", "rq":
            dateFormatter.dateFormat = "yyyy年M月d日"
            let full = dateFormatter.string(from: now)
            dateFormatter.dateFormat = "M月d日"
            return [full, dateFormatter.string(from: now)]
        case "shijian", "sj":
            dateFormatter.dateFormat = "HH:mm"
            let time = dateFormatter.string(from: now)
            dateFormatter.dateFormat = "yyyy年M月d日 HH:mm"
            return [time, dateFormatter.string(from: now)]
        case "xingqi", "xq":
            dateFormatter.dateFormat = "EEEE"
            return [dateFormatter.string(from: now)]
        default:
            return []
        }
    }

    /// 表情与旗帜联想：情绪词与地区名按输入串精确匹配，只做一小张常用表。
    /// 映射照抄旧 PinyinEngine.emojiMap。
    private static let emojiMap: [String: String] = [
        "haha": "😂", "heihei": "😄", "xixi": "😄",
        "kaixin": "😊", "gaoxing": "😊", "nanguo": "😢", "shangxin": "😢",
        "shengqi": "😠", "aixin": "❤️", "xihuan": "❤️",
        "zhongguo": "🇨🇳", "meiguo": "🇺🇸", "riben": "🇯🇵", "hanguo": "🇰🇷",
        "yingguo": "🇬🇧", "faguo": "🇫🇷", "deguo": "🇩🇪",
        "shengri": "🎂", "xinnian": "🧧",
    ]

    /// QWERTY 26 键的邻键表（盲打纠错用）：每个字母的上下左右邻键。
    /// 照抄旧 PinyinEngine.keyboardNeighbors。
    private static let keyboardNeighbors: [Character: [Character]] = [
        "q": ["w", "a"], "w": ["q", "e", "a", "s"], "e": ["w", "r", "s", "d"],
        "r": ["e", "t", "d", "f"], "t": ["r", "y", "f", "g"], "y": ["t", "u", "g", "h"],
        "u": ["y", "i", "h", "j"], "i": ["u", "o", "j", "k"], "o": ["i", "p", "k", "l"],
        "p": ["o", "l"],
        "a": ["q", "w", "s", "z"], "s": ["a", "w", "e", "d", "z", "x"],
        "d": ["s", "e", "r", "f", "x", "c"], "f": ["d", "r", "t", "g", "c", "v"],
        "g": ["f", "t", "y", "h", "v", "b"], "h": ["g", "y", "u", "j", "b", "n"],
        "j": ["h", "u", "i", "k", "n", "m"], "k": ["j", "i", "o", "l", "m"],
        "l": ["k", "o", "p"],
        "z": ["a", "s", "x"], "x": ["z", "s", "d", "c"], "c": ["x", "d", "f", "v"],
        "v": ["c", "f", "g", "b"], "b": ["v", "g", "h", "n"], "n": ["b", "h", "j", "m"],
        "m": ["n", "j", "k"],
    ]

    /// 盲打纠错的替代表达：把输入串里恰好一个字母换成它的邻键，
    /// 每个位置只换一次（去重，上限 32 条）。
    /// 照抄旧 PinyinEngine.neighborSubstitutions。
    private static func neighborSubstitutions(for input: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        let chars = Array(input)
        for index in chars.indices {
            guard let neighbors = keyboardNeighbors[chars[index]] else { continue }
            for neighbor in neighbors {
                var copy = chars
                copy[index] = neighbor
                let substituted = String(copy)
                if seen.insert(substituted).inserted {
                    result.append(substituted)
                    if result.count >= 32 { return result }
                }
            }
        }
        return result
    }
}
