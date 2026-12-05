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
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "book.closed")
                        .font(.title3)
                        .foregroundColor(.primary)
                        .frame(width: 36, height: 36)
                        .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                        .cornerRadius(10)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("当前启用 · 基础词库")
                                .font(.headline)
                            Text("预编译")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Theme.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                                .cornerRadius(10)
                        }
                        Text("雾凇拼音 2026.06.30（librime 1.18.0）")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        Text("中文词条 1,873,609 · 音节序列 以部署产物为准 · 词典体积 约 41 MB")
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
            } header: {
                Text("基础词库与扩展包")
            } footer: {
                Text("内置雾凇拼音 187.4 万词，预编译部署，随安装包内置；外部词库包导入第二阶段推出。词库：雾凇拼音，GPL-3.0。")
            }

            // MARK: - 个人词库与快捷短语
            Section {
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
            } header: {
                Text("个人词库与快捷短语")
            } footer: {
                Text("打字时选过的词由 Rime 自动记忆；自造词与快捷短语可进入列表新增或左滑删除。")
            }

            // MARK: - 无损备份与迁移
            Section {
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
            } header: {
                Text("无损备份与迁移")
            } footer: {
                Text("备份只包含你的个人数据（用户词 + 快捷短语），不含内置词典；恢复时会用备份内容替换当前的用户词与快捷短语。")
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
                infoRow("词典文件", "Rime 部署产物（.table.bin / .prism.bin，随安装包内置）")
                infoRow("词典体积", "约 41 MB（预编译）")
                infoRow("中文词条", "1,873,609")
                infoRow("音节序列", "以部署产物为准")
                infoRow("词典加载机制", "Rime 引擎加载（预编译部署）")
                infoRow("部署方式", "构建机预编译（rime_deployer 部署）")
            }
            Section("数据来源与许可证") {
                infoRow("词库与方案", "雾凇拼音 rime-ice 2026.06.30（GPL-3.0）")
                infoRow("引擎", "librime 1.18.0（BSD-3-Clause）")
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

/// 用户词：读共享容器 RimeData/custom_phrase.txt 里
/// `# 写简用户词` 标记之后的行，每行 `词<Tab>编码`。
/// 标记之前的行是雾凇自带短语，本页只读不写（见 CustomPhraseFile）。
struct UserWordListView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var words: [UserWordEntry] = []
    /// 标记之后无法解析的行（无 Tab 等），原样保留、保存时写回。
    @State private var preservedLines: [String] = []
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

            Section("已保存的用户词") {
                if let loadError {
                    Text(loadError)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else if words.isEmpty {
                    Text("还没有用户词。在上面新增自造词；打字时选过的词由 Rime 自动记忆，不在这里列出。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                } else {
                    ForEach(words) { word in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.text)
                                    .font(.headline)
                                Text(word.code)
                                    .font(.subheadline)
                                    .foregroundColor(Theme.secondary)
                            }
                            Spacer()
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

    // MARK: - 文件读写（custom_phrase.txt 标记之后的部分）

    /// 读文件；读不到文件时显示空态（不是错误）。
    private func loadWords() {
        loadError = nil
        guard CustomPhraseFile.fileURL() != nil else {
            loadError = "拿不到共享容器（App Group 不可用），无法读取用户词库。"
            words = []
            preservedLines = []
            return
        }
        let lines = CustomPhraseFile.userLines()
        var entries: [UserWordEntry] = []
        var kept: [String] = []
        var seenTexts = Set<String>()
        for line in lines {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else {
                kept.append(line)
                continue
            }
            guard seenTexts.insert(parts[0]).inserted else { continue }
            entries.append(UserWordEntry(text: parts[0], code: parts[1]))
        }
        words = entries
        preservedLines = kept
    }

    /// 只重写标记之后的部分（标记之前雾凇自带短语不动）；目录不存在先建。
    private func saveWords() -> Bool {
        guard CustomPhraseFile.fileURL() != nil else {
            saveMessage = "拿不到共享容器，保存失败。"
            return false
        }
        let lines = words.map { "\($0.text)\t\($0.code)" } + preservedLines
        if CustomPhraseFile.writeUserLines(lines) {
            return true
        } else {
            saveMessage = "保存失败：写不进 custom_phrase.txt。"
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
        // 存进 custom_phrase.txt 的编码不带隔音符，如 zhongguo。
        let code = syllables.joined()
        if let existing = words.firstIndex(where: { $0.text == text }) {
            words[existing].code = code
        } else {
            words.append(UserWordEntry(text: text, code: code))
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

/// 一条用户词，对应 custom_phrase.txt 里的一行 `词<Tab>编码`。
/// code 是不带隔音符的拼音编码，如 zhongguo。
struct UserWordEntry: Identifiable {
    let id = UUID()
    var text: String
    var code: String
}

// MARK: - 自定义快捷短语

/// 快捷短语：简码 → 短语，存在共享容器的 shortcuts.json。
/// 格式：[{"code": String, "phrase": String}]。
/// 快捷短语由键盘 Swift 层读取 shortcuts.json，与 Rime 无关；
/// 输入简码后候选栏首位即出短语（键盘 Swift 层优先返回）。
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
/// 恢复 = fileImporter 读回 JSON，校验后按文件名写回对应位置（只写备份里有的文件）。
struct BackupView: View {
    @State private var backupFileURL: URL?
    @State private var showImporter = false
    @State private var message: String?

    var body: some View {
        List {
            Section("导出备份") {
                Text("备份只包含你的个人数据（用户词 + 快捷短语），不含内置词典。")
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
                Text("恢复时会用备份内容替换当前的用户词与快捷短语；备份里没有的文件不改动。")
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
        // 用户词：custom_phrase.txt 整个文件当文本存进 customPhrase。
        if let text = CustomPhraseFile.readText() {
            root["customPhrase"] = text
        } else {
            root["customPhrase"] = NSNull()
        }
        // 快捷短语：shortcuts.json 解析后存进 shortcuts。
        if let url = containerFile("shortcuts.json"),
           let data = try? Data(contentsOf: url),
           let object = try? JSONSerialization.jsonObject(with: data) {
            root["shortcuts"] = object
        } else {
            root["shortcuts"] = NSNull()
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
        // 用户词：customPhrase 是 custom_phrase.txt 的全文；JSON 字符串本身即
        // Unicode 文本，整文件写回 RimeData 目录（目录不存在先建）。
        if let phraseText = root["customPhrase"] as? String,
           !phraseText.isEmpty {
            if CustomPhraseFile.writeText(phraseText) {
                restored.append("用户词")
            }
        }
        // 快捷短语：必须是 [{code, phrase}] 数组；整文件写回容器根目录。
        if let shortcuts = root["shortcuts"] as? [[String: Any]],
           shortcuts.allSatisfy({ $0["code"] is String && $0["phrase"] is String }),
           let url = containerFile("shortcuts.json"),
           let out = try? JSONSerialization.data(
               withJSONObject: shortcuts, options: [.prettyPrinted, .sortedKeys]) {
            do {
                try out.write(to: url, options: [.atomic])
                restored.append("快捷短语")
            } catch {
                // 写失败：不计入 restored，下面统一报“没有可恢复的有效数据”
                // 或只报成功恢复的那部分。
            }
        }
        if restored.isEmpty {
            message = "备份里没有可恢复的有效数据（需要 customPhrase 或 shortcuts）。"
        } else {
            message = "已恢复：\(restored.joined(separator: "、"))。键盘下次出现即生效。"
        }
    }
}
