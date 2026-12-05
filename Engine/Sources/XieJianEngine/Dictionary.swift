import Foundation

/// 词典文件错误。
public enum EngineError: Error, LocalizedError {
    case dictionaryNotFound
    case dictionaryCorrupt(String)

    public var errorDescription: String? {
        switch self {
        case .dictionaryNotFound:
            return "词典文件不存在"
        case .dictionaryCorrupt(let reason):
            return "词典文件损坏：\(reason)"
        }
    }
}

/// 词典文件基本信息（读头部得到）。
public struct DictionaryInfo: Sendable {
    public let version: UInt32
    public let syllableCount: Int
    public let sequenceCount: Int
    public let wordCount: Int
    public let fileSize: Int
}

/// 一条词记录（查词结果）。
struct WordEntry {
    let text: String
    /// log10(词频），负数，越大越常用。
    let logFreq: Float
}

/// mmap 词典读取器。
///
/// 二进制格式见 DictionaryFormat.md：头部 48 字节 + 音节表 + 24 字节定长的序列索引
/// + 变长词条区 + 词条偏移表。文件用 `Data(contentsOf:options: .alwaysMapped)` 映射，
/// 不用的页由系统换出，jetsam 意义上几乎不占脏内存；扩展里绝不 whole-load。
struct Dictionary {
    let info: DictionaryInfo
    let syllables: [String]

    private let data: Data
    private let seqIndexOffset: Int
    private let wordDataOffset: Int
    private let wordOffsetsOffset: Int
    private let seqCount: Int

    private static let headerSize = 48
    private static let seqRecordSize = 24
    private static let maxSeqLen = 8

    init(url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EngineError.dictionaryNotFound
        }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.alwaysMapped])
        } catch {
            throw EngineError.dictionaryCorrupt("无法映射文件：\(error.localizedDescription)")
        }
        guard data.count >= Self.headerSize else {
            throw EngineError.dictionaryCorrupt("文件过小（\(data.count) 字节）")
        }
        guard data[0..<8].elementsEqual("XJDICT01".utf8) else {
            throw EngineError.dictionaryCorrupt("magic 不匹配")
        }
        func u32(_ offset: Int) -> UInt32 {
            data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
        }
        let version = u32(8)
        guard version == 1 else {
            throw EngineError.dictionaryCorrupt("不支持的版本 \(version)")
        }
        let syllableCount = Int(u32(12))
        let seqCount = Int(u32(16))
        let wordCount = Int(u32(20))
        let sylOffset = Int(u32(24))
        let seqIndexOffset = Int(u32(28))
        let wordDataOffset = Int(u32(32))
        let wordOffsetsOffset = Int(u32(40))
        guard syllableCount > 0, seqCount > 0, wordCount > 0,
              sylOffset + 1 <= data.count,
              seqIndexOffset + seqCount * Self.seqRecordSize <= data.count,
              wordDataOffset < data.count,
              wordOffsetsOffset + (wordCount + 1) * 4 <= data.count
        else {
            throw EngineError.dictionaryCorrupt("头部偏移越界")
        }
        // 读音节表
        var syllables: [String] = []
        syllables.reserveCapacity(syllableCount)
        var p = sylOffset
        for _ in 0..<syllableCount {
            let len = Int(data[p])
            p += 1
            guard p + len <= data.count else {
                throw EngineError.dictionaryCorrupt("音节表越界")
            }
            syllables.append(String(decoding: data[p..<(p + len)], as: UTF8.self))
            p += len
        }
        self.data = data
        self.syllables = syllables
        self.seqIndexOffset = seqIndexOffset
        self.wordDataOffset = wordDataOffset
        self.wordOffsetsOffset = wordOffsetsOffset
        self.seqCount = seqCount
        self.info = DictionaryInfo(
            version: version,
            syllableCount: syllableCount,
            sequenceCount: seqCount,
            wordCount: wordCount,
            fileSize: data.count
        )
    }

    // MARK: - 序列索引

    /// 读第 index 条序列记录：(音节数， 音节 ID 列表， 词起始下标， 词条数）。
    private func seqRecord(at index: Int) -> (len: Int, ids: [Int], wordOffset: Int, wordCount: Int) {
        let base = seqIndexOffset + index * Self.seqRecordSize
        let len = Int(data[base])
        var ids: [Int] = []
        ids.reserveCapacity(len)
        for k in 0..<len {
            let id = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: base + 2 + 2 * k, as: UInt16.self) }
            ids.append(Int(id))
        }
        let wordOffset = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: base + 18, as: UInt32.self) })
        let wordCount = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: base + 22, as: UInt16.self) })
        return (len, ids, wordOffset, wordCount)
    }

    /// 比较索引里的第 index 条序列与目标序列：按 (长度， 音节 ID 字典序）比较。
    /// 返回 -1 / 0 / 1。
    private func compareRecord(at index: Int, with target: [Int]) -> Int {
        let base = seqIndexOffset + index * Self.seqRecordSize
        let len = Int(data[base])
        if len != target.count {
            return len < target.count ? -1 : 1
        }
        for k in 0..<len {
            let id = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: base + 2 + 2 * k, as: UInt16.self) })
            if id != target[k] {
                return id < target[k] ? -1 : 1
            }
        }
        return 0
    }

    /// 查某个音节序列对应的全部词条（已按词频降序）。查不到返回空数组。
    func words(for sequence: [Int]) -> [WordEntry] {
        guard !sequence.isEmpty, sequence.count <= Self.maxSeqLen else { return [] }
        var lo = 0
        var hi = seqCount
        while lo < hi {
            let mid = (lo + hi) / 2
            if compareRecord(at: mid, with: sequence) < 0 {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        guard lo < seqCount, compareRecord(at: lo, with: sequence) == 0 else {
            return []
        }
        let record = seqRecord(at: lo)
        return readWords(offset: record.wordOffset, count: record.wordCount)
    }

    /// 每个音节作为序列首音节时对应的词条总数（简拼/尾巴展开时按它排序）。
    /// 初始化时算一次，之后查表。
    func firstSyllableWordCounts() -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for index in 0..<seqCount {
            let record = seqRecord(at: index)
            guard let first = record.ids.first else { continue }
            counts[first, default: 0] += record.wordCount
        }
        return counts
    }

    /// 用偏移表 O(1) 定位并解析词条。
    private func readWords(offset: Int, count: Int) -> [WordEntry] {        var result: [WordEntry] = []
        result.reserveCapacity(count)
        for k in 0..<count {
            let rel = Int(data.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: wordOffsetsOffset + (offset + k) * 4, as: UInt32.self)
            })
            let p = wordDataOffset + rel
            guard p + 4 <= data.count else { continue }
            let textLen = Int(data[p])
            guard p + 4 + textLen + 4 <= data.count else { continue }
            let text = String(decoding: data[(p + 4)..<(p + 4 + textLen)], as: UTF8.self)
            let logFreq = data.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: p + 4 + textLen, as: Float.self)
            }
            result.append(WordEntry(text: text, logFreq: logFreq))
        }
        return result
    }
}
