import SwiftUI

/// 用户词库页：读共享容器里的 user-learning.json。
///
/// 文件格式：
/// {"words": [{"text": String, "syllables": [String], "count": Int, "lastUsed": ISO8601}],
///  "bigrams": [...]}
/// bigrams 的结构由引擎定，本页不解析、不改动，保存时原样写回。
struct UserWordsView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var words: [UserWordEntry] = []
    @State private var loadError: String?
    @State private var newText = ""
    @State private var newPinyin = ""
    @State private var formError: String?
    @State private var saveMessage: String?

    var body: some View {
        List {
            Section("新增自造词") {
                TextField("词，例如：中国", text: $newText)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                TextField("拼音字母，例如：zhong'guo", text: $newPinyin)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                if let formError {
                    Text(formError)
                        .font(.footnote)
                        .foregroundColor(.red)
                }
                Button("保存自造词") { addWord() }
                if let saveMessage {
                    Text(saveMessage)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }

            Section("已学习的词") {
                if let loadError {
                    Text(loadError)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else if words.isEmpty {
                    Text("还没有学习到的词。打字时多选词，选过的词会自动出现在这里；也可以在上面新增自造词。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else {
                    ForEach(words) { word in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.text)
                                    .font(.headline)
                                    .foregroundColor(Theme.text(isDark: settings.isDark))
                                Text(word.syllables.joined(separator: "'"))
                                    .font(.subheadline)
                                    .foregroundColor(Theme.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("用过 \(word.count) 次")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.secondary)
                                if let lastUsed = word.lastUsed {
                                    Text(lastUsed, style: .date)
                                        .font(.footnote)
                                        .foregroundColor(Theme.secondary)
                                }
                            }
                        }
                    }
                    .onDelete(perform: deleteWords)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("用户词库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("刷新") { loadWords() }
            }
        }
        .onAppear { loadWords() }
    }

    // MARK: - 文件读写

    private func learningFileURL() -> URL? {
        FileManager.xieJianSharedContainer?
            .appendingPathComponent("user-learning.json")
    }

    /// 读文件；读不到文件时显示空态（不是错误）。
    private func loadWords() {
        loadError = nil
        guard let url = learningFileURL() else {
            loadError = "拿不到共享容器（App Group 不可用），无法读取用户词库。"
            words = []
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            // 文件不存在：键盘还没写过学习数据，显示空态。
            words = []
            return
        }
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let rawWords = root["words"] as? [[String: Any]]
        else {
            loadError = "user-learning.json 格式不对，无法读取。"
            words = []
            return
        }
        words = rawWords.compactMap { UserWordEntry(dict: $0) }
            .sorted { $0.count > $1.count }
    }

    /// 整文件读出、只改 words 数组、原样写回（bigrams 不动）。
    private func saveWords() -> Bool {
        guard let url = learningFileURL() else {
            saveMessage = "拿不到共享容器，保存失败。"
            return false
        }
        var root: [String: Any] = [:]
        if let data = try? Data(contentsOf: url),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = existing
        }
        root["words"] = words.map { $0.dictionary }
        do {
            let data = try JSONSerialization.data(
                withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            saveMessage = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    // MARK: - 新增 / 删除

    private func addWord() {
        formError = nil
        saveMessage = nil
        let text = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pinyin = newPinyin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            formError = "词不能为空。"
            return
        }
        // 拼音只允许小写字母 a-z 和隔音符 '。
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz'")
        guard !pinyin.isEmpty, pinyin.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            formError = "拼音只能用小写字母 a-z 和隔音符 '，例如：zhong'guo。"
            return
        }
        let syllables = pinyin.split(separator: "'", omittingEmptySubsequences: false)
            .map(String.init)
        guard !syllables.contains(where: { $0.isEmpty }) else {
            formError = "拼音里不能有连续或首尾的 '，每个音节至少一个字母。"
            return
        }
        if let existing = words.firstIndex(where: { $0.text == text }) {
            words[existing].syllables = syllables
            words[existing].count += 1
            words[existing].lastUsed = Date()
        } else {
            words.append(UserWordEntry(
                text: text, syllables: syllables, count: 1, lastUsed: Date()))
        }
        if saveWords() {
            saveMessage = "已保存「\(text)」，键盘下次出现即生效。"
            newText = ""
            newPinyin = ""
        }
    }

    private func deleteWords(at offsets: IndexSet) {
        words.remove(atOffsets: offsets)
        if saveWords() {
            saveMessage = "已删除，键盘下次出现即生效。"
        }
    }
}

/// 一条用户词。lastUsed 解析失败时只丢时间，不丢整条词。
struct UserWordEntry: Identifiable {
    let id = UUID()
    var text: String
    var syllables: [String]
    var count: Int
    var lastUsed: Date?

    init(text: String, syllables: [String], count: Int, lastUsed: Date?) {
        self.text = text
        self.syllables = syllables
        self.count = count
        self.lastUsed = lastUsed
    }

    init?(dict: [String: Any]) {
        guard let text = dict["text"] as? String, !text.isEmpty,
              let syllables = dict["syllables"] as? [String], !syllables.isEmpty
        else { return nil }
        self.text = text
        self.syllables = syllables
        self.count = dict["count"] as? Int ?? 1
        if let lastUsedString = dict["lastUsed"] as? String {
            self.lastUsed = ISO8601Date.parse(lastUsedString)
        } else {
            self.lastUsed = nil
        }
    }

    var dictionary: [String: Any] {
        var dict: [String: Any] = [
            "text": text,
            "syllables": syllables,
            "count": count,
        ]
        if let lastUsed {
            dict["lastUsed"] = ISO8601Date.string(from: lastUsed)
        }
        return dict
    }
}
