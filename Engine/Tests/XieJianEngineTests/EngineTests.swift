import XCTest
@testable import XieJianEngine

/// 引擎单元测试。跑法（Codemagic 构建机或有 Swift 工具链的 Mac）：
///   cd Engine && swift test
///
/// 词典文件通过源码相对路径定位（`Keyboard/dict.bin` 在仓库里随项目提交），
/// 不用 Bundle 资源，避免把 3.5 MB 的二进制再复制一份进测试 target。
final class EngineTests: XCTestCase {
    private func dictURL() -> URL {
        let thisFile = URL(fileURLWithPath: #file)
        return thisFile
            .deletingLastPathComponent() // EngineTests.swift 所在目录
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Engine
            .deletingLastPathComponent() // XieJian（项目根目录）
            .appendingPathComponent("Keyboard/dict.bin")
    }

    private func makeEngine() async throws -> PinyinEngine {
        try await PinyinEngine(
            dictionaryURL: dictURL(),
            userDataDirectory: nil, // 测试用内存自学习，不写文件
            settings: EngineSettings()
        )
    }

    // MARK: - 词典

    func testDictionaryLoadsAndInfo() async throws {
        let engine = try await makeEngine()
        let info = await engine.dictionaryInfo
        XCTAssertEqual(info.version, 1)
        XCTAssertEqual(info.syllableCount, 416)
        XCTAssertEqual(info.sequenceCount, 64_970)
        XCTAssertEqual(info.wordCount, 99_558)
        XCTAssertEqual(info.fileSize, 3_622_669)
    }

    func testSyllableTable() {
        XCTAssertEqual(allSyllables.count, 416)
        XCTAssertEqual(syllableID["zhong"], 398) // 字母序下标，随表变动需同步改
        XCTAssertTrue(syllables(withPrefix: "zh").contains("zhong"))
        XCTAssertTrue(syllables(withPrefix: "g").contains("guo"))
        XCTAssertEqual(syllableID["v"], nil) // v 不是音节，只是输入时的 ü 写法
    }

    // MARK: - 候选查询

    func testCandidatesBasic() async throws {
        let engine = try await makeEngine()
        let zhongguo = await engine.candidates(for: "zhongguo")
        XCTAssertEqual(zhongguo.first?.text, "中国")
        let nihao = await engine.candidates(for: "nihao")
        XCTAssertEqual(nihao.first?.text, "你好")
        let wo = await engine.candidates(for: "wo")
        XCTAssertEqual(wo.first?.text, "我")
        let de = await engine.candidates(for: "de")
        XCTAssertEqual(de.first?.text, "的")
    }

    func testCustomWord() async throws {
        // Data/custom-words.txt 里的人工加词：写简 xie jian。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "xiejian")
        XCTAssertTrue(result.contains { $0.text == "写简" })
    }

    func testXieJianFirstCandidate() async throws {
        // "xiejian" 的精确词是写简，必须排首位；2026-12-06 真机 0.1.0 上
        // 首选曾出现 歹（它只在 [dai] 序列里），回归测试防住。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "xiejian")
        XCTAssertEqual(result.first?.text, "写简")
        XCTAssertFalse(result.contains { $0.text == "歹" })
        XCTAssertFalse(result.contains { $0.text == "歇脚" })
        XCTAssertFalse(result.contains { $0.text == "斜角" })
        XCTAssertFalse(result.contains { $0.text == "斜交" })
    }

    func testCompleteSegmentationRanksFirst() {
        // 完整切分必须排在不完整尾巴切分前面：尾巴惩罚 -0.12 比补一个
        // 完整音节（最贵 -0.09）更贵，否则 [xie]+尾巴"jian" 会压过 [xie, jian]。
        let seg = SegmentationEngine(syllableID: syllableID, allSyllables: allSyllables)
        let xiejian = seg.segment("xiejian")
        XCTAssertEqual(xiejian.first?.syllables.map { allSyllables[$0] }, ["xie", "jian"])
        XCTAssertNil(xiejian.first?.incompleteTail)
        let xian = seg.segment("xi'an")
        XCTAssertEqual(xian.first?.syllables.map { allSyllables[$0] }, ["xi", "an"])
        XCTAssertNil(xian.first?.incompleteTail)
    }

    func testNeighborCorrection() async throws {
        // "zhonggup"：末尾 p 是 o 的邻键，应纠错出中国。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "zhonggup")
        XCTAssertTrue(result.contains { $0.text == "中国" })
    }

    func testDateShortcuts() async throws {
        let engine = try await makeEngine()
        let riqi = await engine.candidates(for: "riqi")
        XCTAssertTrue(riqi.contains {
            $0.text.contains("年") && $0.text.contains("月") && $0.text.contains("日")
        })
        let shijian = await engine.candidates(for: "shijian")
        XCTAssertTrue(shijian.contains { $0.text.contains(":") })
        let xingqi = await engine.candidates(for: "xingqi")
        XCTAssertTrue(xingqi.contains { $0.text.hasPrefix("星期") })
    }

    func testEmojiSuggestion() async throws {
        let engine = try await makeEngine()
        let haha = await engine.candidates(for: "haha")
        XCTAssertTrue(haha.contains { $0.text == "😂" })
        let zhongguo = await engine.candidates(for: "zhongguo")
        XCTAssertEqual(zhongguo.first?.text, "中国")
        XCTAssertTrue(zhongguo.contains { $0.text == "🇨🇳" })
    }

    func testShortcutPhrase() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = #"[{"code": "dz", "phrase": "北京市海淀区"}]"#.data(using: .utf8)!
        try json.write(to: dir.appendingPathComponent("shortcuts.json"))
        let engine = try await PinyinEngine(
            dictionaryURL: dictURL(), userDataDirectory: dir, settings: EngineSettings())
        let result = await engine.candidates(for: "dz")
        XCTAssertEqual(result.first?.text, "北京市海淀区")
        try? FileManager.default.removeItem(at: dir)
    }

    func testRemoveLearnedWord() async throws {
        let engine = try await makeEngine()
        let custom = Candidate(
            text: "写简输入法", syllables: ["xie", "jian", "shu", "ru", "fa"],
            isFuzzy: false, isJianpin: false, score: 0)
        await engine.commit(candidate: custom, precedingText: nil)
        var result = await engine.candidates(for: "xiejianshurufa")
        XCTAssertTrue(result.contains { $0.text == "写简输入法" })
        await engine.removeLearnedWord("写简输入法")
        result = await engine.candidates(for: "xiejianshurufa")
        XCTAssertFalse(result.contains { $0.text == "写简输入法" })
    }

    func testIncompleteTail() async throws {
        // "zhongg" 的尾巴 "g" 是 guo/guan 等的开头，应展开出中国。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "zhongg")
        XCTAssertTrue(result.contains { $0.text == "中国" })
    }

    func testApostropheSeparator() async throws {
        // "xi'an" 必须断在 xi | an，得到西安，而不是先/闲。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "xi'an")
        XCTAssertEqual(result.first?.text, "西安")
        XCTAssertEqual(result.first?.syllables, ["xi", "an"])
    }

    func testFuzzy() async throws {
        // 默认开 zh/z：输入 "zongguo"（z 代 zh）应模糊出中国，且标记 isFuzzy。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "zongguo")
        XCTAssertTrue(result.contains { $0.text == "中国" && $0.isFuzzy })
    }

    func testJianpin() async throws {
        // 简拼 "zg" 应展开出中国，标记 isJianpin。
        let engine = try await makeEngine()
        let result = await engine.candidates(for: "zg")
        XCTAssertTrue(result.contains { $0.text == "中国" && $0.isJianpin })
    }

    func testEmptyAndInvalidInput() async throws {
        let engine = try await makeEngine()
        let empty = await engine.candidates(for: "")
        XCTAssertTrue(empty.isEmpty)
        let digits = await engine.candidates(for: "123")
        XCTAssertTrue(digits.isEmpty)
        let mixed = await engine.candidates(for: "zhong1guo")
        XCTAssertTrue(mixed.isEmpty)
    }

    // MARK: - 切分与模糊音（内部 API）

    func testSegmentation() {
        let seg = SegmentationEngine(syllableID: syllableID, allSyllables: allSyllables)
        let zhongguo = seg.segment("zhongguo")
        XCTAssertEqual(zhongguo.first?.syllables.map { allSyllables[$0] }, ["zhong", "guo"])
        let tail = seg.segment("zhongg")
        XCTAssertTrue(tail.contains { $0.incompleteTail == "g" })
        let apostrophe = seg.segment("xi'an")
        // 含 [xi, an] 完整切分（不一定是第一条：[xi] + 尾巴 "an" 的切分分数
        // 更高，因为尾巴惩罚 -0.05 小于多一个音节的 -0.1；两条都保留）。
        XCTAssertTrue(apostrophe.contains {
            $0.syllables.map { allSyllables[$0] } == ["xi", "an"] && $0.incompleteTail == nil
        })
        // 长输入的自然切法不能在 beam 里被短音节切法挤掉（覆盖分的作用）。
        let long = seg.segment("xiejianshurufa")
        XCTAssertTrue(long.contains {
            $0.syllables.map { allSyllables[$0] } == ["xie", "jian", "shu", "ru", "fa"]
        })
    }

    func testFuzzyCounterpart() {
        XCTAssertEqual(Fuzzy.counterpart(of: "zhang", for: .zhZ), "zang")
        XCTAssertEqual(Fuzzy.counterpart(of: "zang", for: .zhZ), "zhang")
        XCTAssertEqual(Fuzzy.counterpart(of: "zhan", for: .angAn), "zhang")
        XCTAssertEqual(Fuzzy.counterpart(of: "zhang", for: .angAn), "zhan")
        XCTAssertEqual(Fuzzy.counterpart(of: "deng", for: .engEn), "den")
        XCTAssertEqual(Fuzzy.counterpart(of: "lin", for: .ingIn), "ling")
        XCTAssertNil(Fuzzy.counterpart(of: "wo", for: .zhZ)) // 无 zh/z 声母
        // "ng" 对换出 "lg"，但 "lg" 不是合法音节：counterpart 只做字面对换
        // （返回 "lg"），真正丢弃非法变体的是 variants（按音节表过滤）。
        XCTAssertEqual(Fuzzy.counterpart(of: "ng", for: .nL), "lg")
        XCTAssertFalse(Fuzzy.variants(of: "ng", enabledGroups: [.nL], syllableID: syllableID).contains("lg"))
    }

    // MARK: - 自学习

    func testUserLearning() {
        let learning = UserLearning(directory: nil) // 内存模式
        XCTAssertEqual(learning.bonus(for: "测试"), 0)
        learning.record(word: "测试", syllables: ["ce", "shi"], previousWord: nil)
        XCTAssertGreaterThan(learning.bonus(for: "测试"), 0)
        XCTAssertEqual(learning.bigramBonus(prev: "你", next: "测试"), 0)
        learning.record(word: "测试", syllables: ["ce", "shi"], previousWord: "你")
        XCTAssertEqual(learning.bigramBonus(prev: "你", next: "测试"), 0.3)
        learning.clear()
        XCTAssertEqual(learning.bonus(for: "测试"), 0)
        XCTAssertEqual(learning.bigramBonus(prev: "你", next: "测试"), 0)
    }

    func testCommitAndClearDoNotCrash() async throws {
        let engine = try await makeEngine()
        let first = await engine.candidates(for: "zhongguo").first
        XCTAssertNotNil(first)
        if let candidate = first {
            await engine.commit(candidate: candidate, precedingText: "我是")
            let again = await engine.candidates(for: "zhongguo")
            XCTAssertEqual(again.first?.text, "中国")
        }
        await engine.clearUserData()
        let afterClear = await engine.candidates(for: "zhongguo")
        XCTAssertEqual(afterClear.first?.text, "中国")
    }

    // MARK: - 用户词（自造词）

    func testUserWordLookup() async throws {
        // "写简输入法"不在 CC-CEDICT 里：只有用户词这条路能把它找出来。
        let engine = try await makeEngine()
        let custom = Candidate(text: "写简输入法",
                               syllables: ["xie", "jian", "shu", "ru", "fa"],
                               isFuzzy: false, isJianpin: false, score: 0)
        await engine.commit(candidate: custom, precedingText: nil)
        let result = await engine.candidates(for: "xiejianshurufa")
        XCTAssertTrue(result.contains { $0.text == "写简输入法" })
    }

    func testLearnDisabledDoesNotRecord() async throws {
        var settings = EngineSettings()
        settings.learnEnabled = false
        let engine = try await PinyinEngine(
            dictionaryURL: dictURL(),
            userDataDirectory: nil,
            settings: settings
        )
        let custom = Candidate(text: "写简输入法",
                               syllables: ["xie", "jian", "shu", "ru", "fa"],
                               isFuzzy: false, isJianpin: false, score: 0)
        await engine.commit(candidate: custom, precedingText: nil)
        let result = await engine.candidates(for: "xiejianshurufa")
        XCTAssertFalse(result.contains { $0.text == "写简输入法" })
    }

    /// user-learning.json 的 lastUsed 必须是 ISO8601 字符串（主 App 按
    /// 字符串解析）；写成数字时间戳会导致主 App 改写后引擎再读时解码失败、
    /// 学习数据整份丢失。本测试在临时目录里做一轮写 → 读 → 再加载。
    func testLearningFileRoundTripUsesISO8601() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let learning = UserLearning(directory: dir)
        learning.record(word: "测试", syllables: ["ce", "shi"], previousWord: nil)
        let url = dir.appendingPathComponent("user-learning.json")
        let raw = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: raw) as? [String: Any]
        let words = json?["words"] as? [[String: Any]]
        XCTAssertEqual(words?.first?["text"] as? String, "测试")
        let lastUsed = words?.first?["lastUsed"]
        XCTAssertTrue(lastUsed is String,
                      "lastUsed 应为 ISO8601 字符串，实际：\(String(describing: lastUsed))")
        // 重新加载后数据还在（模拟主 App 改写文件后键盘再读）。
        let reloaded = UserLearning(directory: dir)
        XCTAssertGreaterThan(reloaded.bonus(for: "测试"), 0)
    }
}
