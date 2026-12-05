import SwiftUI
import UniformTypeIdentifiers

/// 词库数据（0.2.0 起照 Lokey 词库数据页重做）：
/// 同步状态卡 → 基础词库与扩展包 → 个人词库与快捷短语 → 无损备份与迁移。
/// 没有 Pro 付费墙，也没有 Lokey 那种 21 天衰减（我们不做衰减），不写。
struct UserWordsView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var keyboardAdded = false
    @State private var fullAccess = false
    @State private var wordCount = 0
    @State private var shortcutCount = 0

    var body: some View {
        List {
            // MARK: - 同步状态卡
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "externaldrive")
                        .font(.title3)
                        .foregroundColor(.primary)
                        .frame(width: 36, height: 36)
                        .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                        .cornerRadius(10)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fullAccess ? "已连接" : "词库扩展与同步待连接")
                            .font(.headline)
                        Text("外部词库包、个人词库与快捷短语均保存在本机，开启「允许完全访问」后与键盘同步（0 联网）。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                    Spacer()
                    if !fullAccess {
                        NavigationLink(destination: SetupWizardView()) {
                            Text("去开启 ↗")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                                .cornerRadius(14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // MARK: - 基础词库与扩展包
            Section("基础词库与扩展包") {
                HStack(spacing: 12) {
                    Image(systemName: "book.closed")
                        .font(.title3)
                        .foregroundColor(.primary)
                        .frame(width: 36, height: 36)
                        .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                        .cornerRadius(10)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("当前启用 · 内置基础词库")
                                .font(.headline)
                            Text("按需直读")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Theme.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                                .cornerRadius(10)
                        }
                        Text("中文词条 99,558 · 音节序列 64,970 · 词典体积 3.5 MB")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                }
                NavigationLink(destination: DictionaryInfoView()) {
                    HStack(spacing: 12) {
                        Image(systemName: "gearshape")
                            .font(.title3)
                            .foregroundColor(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("管理基础词库与已安装包")
                            .font(.headline)
                    }
                }
            } footer: {
                Text("内置 9.9 万词开放许可纯净词库，按需直读不占运行内存；外部词库包导入第二阶段推出。授权协议 CC-BY-SA-4.0（CC-CEDICT、wordfreq）。")
            }

            // MARK: - 个人词库与快捷短语
            Section("个人词库与快捷短语") {
                NavigationLink(destination: UserWordListView()) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.rectangle.stack")
                            .font(.title3)
                            .foregroundColor(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("本地常用与自造词库")
                            .font(.headline)
                        Spacer()
                        Text("\(wordCount) 条")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                }
                NavigationLink(destination: ShortcutsView()) {
                    HStack(spacing: 12) {
                        Image(systemName: "bolt")
                            .font(.title3)
                            .foregroundColor(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("自定义快捷短语")
                            .font(.headline)
                        Spacer()
                        Text("\(shortcutCount) 条")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                }
            } footer: {
                Text("日常选词会自动记入本机词库；长按候选栏中的个人词可删除，也可进入列表左滑管理。")
            }

            // MARK: - 无损备份与迁移
            Section("无损备份与迁移") {
                NavigationLink(destination: BackupView()) {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.title3)
                            .foregroundColor(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("个人数据备份与迁移")
                            .font(.headline)
                    }
                }
            } footer: {
                Text("备份只包含你的个人数据（学习词库 + 快捷短语），不含内置词典；恢复时按词条合并，不覆盖已有的词。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("词库数据")
        .onAppear {
            let status = SettingsStore.keyboardStatus()
            keyboardAdded = status.added
            fullAccess = status.fullAccess
            wordCount = SettingsStore.userWordCount()
            shortcutCount = SettingsStore.shortcutCount()
        }
    }
}

// MARK: - 词典信息

/// 基础词库详情：条目数、体积、加载机制、数据来源。
struct DictionaryInfoView: View {
    var body: some View {
        List {
            Section("内置基础词库") {
                infoRow("词典文件", "dict.bin（随安装包内置）")
                infoRow("词典体积", "3.5 MB")
                infoRow("中文词条", "99,558")
                infoRow("音节序列", "64,970")
                infoRow("音节", "416")
                infoRow("词典加载机制", "只读零拷贝 mmap")
                infoRow("构建脚本", "Tools/build-dict.py（构建机现场编译）")
            }
            Section("数据来源与许可证") {
                infoRow("词条", "CC-CEDICT（CC BY-SA 4.0）")
                infoRow("词频", "wordfreq（CC BY-SA 4.0，含 SUBTLEX-CH）")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("词典信息")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundColor(Theme.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - 本地常用与自造词库（原用户词库页，改成子页）

/// 读共享容器里的 user-learning.json。
///
/// 文件格式：
/// {"words": [{"text": String, "syllables": [String], "count": Int, "lastUsed": ISO8601}],
///  "bigrams": [...]}
/// bigrams 的结构由引擎定，本页不解析、不改动，保存时原样写回。
struct UserWordListView: View {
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
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("本地常用与自造词库")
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

// MARK: - 自定义快捷短语

/// 快捷短语：简码 → 短语，存在共享容器的 shortcuts.json。
/// 格式与引擎 UserShortcuts 读的格式一致：[{"code": String, "phrase": String}]。
/// 输入简码后候选栏首位即出短语（引擎在 candidates() 里优先返回）。
struct ShortcutsView: View {
    @State private var shortcuts: [ShortcutEntry] = []
    @State private var loadError: String?
    @State private var newCode = ""
    @State private var newPhrase = ""
    @State private var formError: String?
    @State private var saveMessage: String?

    var body: some View {
        List {
            Section("新增快捷短语") {
                TextField("简码，例如：dz", text: $newCode)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                TextField("短语，例如：北京市海淀区", text: $newPhrase)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                if let formError {
                    Text(formError)
                        .font(.footnote)
                        .foregroundColor(.red)
                }
                Button("保存快捷短语") { addShortcut() }
                if let saveMessage {
                    Text(saveMessage)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }

            Section("已保存的快捷短语") {
                if let loadError {
                    Text(loadError)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else if shortcuts.isEmpty {
                    Text("还没有快捷短语。输入简码后候选栏首位即出短语。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else {
                    ForEach(shortcuts) { entry in
                        HStack {
                            Text(entry.code)
                                .font(.headline)
                                .foregroundColor(Theme.secondary)
                            Spacer()
                            Text(entry.phrase)
                                .font(.headline)
                        }
                    }
                    .onDelete(perform: deleteShortcuts)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("自定义快捷短语")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadShortcuts() }
    }

    private func shortcutsFileURL() -> URL? {
        FileManager.xieJianSharedContainer?
            .appendingPathComponent("shortcuts.json")
    }

    private func loadShortcuts() {
        loadError = nil
        guard let url = shortcutsFileURL() else {
            loadError = "拿不到共享容器（App Group 不可用），无法读取快捷短语。"
            shortcuts = []
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            shortcuts = []
            return
        }
        guard let entries = try? JSONDecoder().decode([ShortcutEntry].self, from: data) else {
            loadError = "shortcuts.json 格式不对，无法读取。"
            shortcuts = []
            return
        }
        shortcuts = entries
    }

    private func saveShortcuts() -> Bool {
        guard let url = shortcutsFileURL() else {
            saveMessage = "拿不到共享容器，保存失败。"
            return false
        }
        do {
            let data = try JSONEncoder().encode(shortcuts)
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            saveMessage = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    private func addShortcut() {
        formError = nil
        saveMessage = nil
        let code = newCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let phrase = newPhrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, !phrase.isEmpty else {
            formError = "简码和短语都不能为空。"
            return
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz")
        guard code.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            formError = "简码只能用小写字母 a-z。"
            return
        }
        guard code.count <= 20 else {
            formError = "简码最长 20 个字母。"
            return
        }
        if let existing = shortcuts.firstIndex(where: { $0.code == code }) {
            shortcuts[existing] = ShortcutEntry(code: code, phrase: phrase)
        } else {
            shortcuts.append(ShortcutEntry(code: code, phrase: phrase))
        }
        if saveShortcuts() {
            saveMessage = "已保存「\(code) → \(phrase)」，键盘下次出现即生效。"
            newCode = ""
            newPhrase = ""
        }
    }

    private func deleteShortcuts(at offsets: IndexSet) {
        shortcuts.remove(atOffsets: offsets)
        if saveShortcuts() {
            saveMessage = "已删除，键盘下次出现即生效。"
        }
    }
}

// MARK: - 无损备份与迁移

/// 个人数据备份与迁移：导出 = 把合并 JSON 写进临时文件，用 ShareLink 分享；
/// 恢复 = fileImporter 读回 JSON，校验后按词条合并写回共享容器（只写备份里有的文件）。
struct BackupView: View {
    @State private var backupFileURL: URL?
    @State private var showImporter = false
    @State private var message: String?

    var body: some View {
        List {
            Section("导出备份") {
                Text("备份只包含你的个人数据（学习词库 + 快捷短语），不含内置词典。")
                    .font(.subheadline)
                    .foregroundColor(Theme.secondary)
                Button("生成备份文件") { buildBackup() }
                if let backupFileURL {
                    ShareLink(item: backupFileURL,
                              preview: SharePreview("写简备份.json", image: Image(systemName: "arrow.triangle.2.circlepath"))) {
                        Label("分享备份文件", systemImage: "square.and.arrow.up")
                    }
                }
            }
            Section("恢复备份") {
                Text("恢复时按词条合并，不覆盖已有的词；备份里没有的文件不改动。")
                    .font(.subheadline)
                    .foregroundColor(Theme.secondary)
                Button("选择备份文件恢复") { showImporter = true }
            }
            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("个人数据备份与迁移")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                restoreBackup(from: url)
            case .failure(let error):
                message = "读取备份文件失败：\(error.localizedDescription)"
            }
        }
    }

    private func containerFile(_ name: String) -> URL? {
        FileManager.xieJianSharedContainer?.appendingPathComponent(name)
    }

    private func buildBackup() {
        guard FileManager.xieJianSharedContainer != nil else {
            message = "拿不到共享容器（App Group 不可用），没有可备份的数据。"
            return
        }
        var root: [String: Any] = ["version": 1]
        for name in ["user-learning.json", "shortcuts.json"] {
            if let url = containerFile(name),
               let data = try? Data(contentsOf: url),
               let object = try? JSONSerialization.jsonObject(with: data) {
                root[name] = object
            } else {
                root[name] = NSNull()
            }
        }
        do {
            let data = try JSONSerialization.data(
                withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
            // 写进临时文件再分享（URL 一定能 ShareLink；FileDocument 的
            // Transferable 适配不确定，不赌）。
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("写简备份.json")
            try data.write(to: url, options: [.atomic])
            backupFileURL = url
            message = "备份已生成，点「分享备份文件」保存到文件或发给自己。"
        } catch {
            message = "生成备份失败：\(error.localizedDescription)"
        }
    }

    private func restoreBackup(from url: URL) {
        guard FileManager.xieJianSharedContainer != nil else {
            message = "拿不到共享容器（App Group 不可用），无法恢复。"
            return
        }
        guard url.startAccessingSecurityScopedResource() else {
            message = "打不开这个备份文件。"
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            message = "备份文件格式不对，无法恢复。"
            return
        }
        var restored: [String] = []
        // 学习词库：必须是含 words 数组的字典；按词条合并（同词取次数多的，
        // 缺的追加；bigrams 只追加没有的），不覆盖已有的词。
        if let learning = root["user-learning.json"] as? [String: Any],
           let backupWords = learning["words"] as? [[String: Any]],
           let url = containerFile("user-learning.json") {
            var merged: [String: Any] = [:]
            if let data = try? Data(contentsOf: url),
               let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                merged = existing
            }
            var existingWords = merged["words"] as? [[String: Any]] ?? []
            for backupWord in backupWords {
                guard let text = backupWord["text"] as? String, !text.isEmpty else { continue }
                if let index = existingWords.firstIndex(where: { $0["text"] as? String == text }) {
                    let oldCount = existingWords[index]["count"] as? Int ?? 0
                    let newCount = backupWord["count"] as? Int ?? 0
                    if newCount > oldCount {
                        existingWords[index] = backupWord
                    }
                } else {
                    existingWords.append(backupWord)
                }
            }
            merged["words"] = existingWords
            if let backupBigrams = learning["bigrams"] as? [[String: Any]] {
                var existingBigrams = merged["bigrams"] as? [[String: Any]] ?? []
                let existingKeys = Set(existingBigrams.compactMap {
                    try? JSONSerialization.data(withJSONObject: $0)
                }.map { String(decoding: $0, as: UTF8.self) })
                for bigram in backupBigrams {
                    guard let keyData = try? JSONSerialization.data(withJSONObject: bigram) else { continue }
                    let key = String(decoding: keyData, as: UTF8.self)
                    if !existingKeys.contains(key) {
                        existingBigrams.append(bigram)
                    }
                }
                merged["bigrams"] = existingBigrams
            }
            if let out = try? JSONSerialization.data(
                withJSONObject: merged, options: [.prettyPrinted, .sortedKeys]) {
                try? out.write(to: url, options: [.atomic])
                restored.append("学习词库")
            }
        }
        // 快捷短语：必须是 [{code, phrase}] 数组；同简码以备份的为准，缺的追加。
        if let shortcuts = root["shortcuts.json"] as? [[String: Any]],
           shortcuts.allSatisfy({ $0["code"] is String && $0["phrase"] is String }),
           let url = containerFile("shortcuts.json") {
            var merged: [[String: Any]] = []
            if let data = try? Data(contentsOf: url),
               let existing = try? JSONDecoder().decode([ShortcutEntry].self, from: data) {
                merged = existing.map { ["code": $0.code, "phrase": $0.phrase] }
            }
            for entry in shortcuts {
                guard let code = entry["code"] as? String else { continue }
                if let index = merged.firstIndex(where: { $0["code"] as? String == code }) {
                    merged[index] = entry
                } else {
                    merged.append(entry)
                }
            }
            if let out = try? JSONSerialization.data(
                withJSONObject: merged, options: [.prettyPrinted, .sortedKeys]) {
                try? out.write(to: url, options: [.atomic])
                restored.append("快捷短语")
            }
        }
        if restored.isEmpty {
            message = "备份里没有可恢复的有效数据（需要 user-learning.json 或 shortcuts.json）。"
        } else {
            message = "已恢复：\(restored.joined(separator: "、"))。键盘下次出现即生效。"
        }
    }
}
