import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var showClearConfirm = false
    @State private var clearMessage: String?

    var body: some View {
        List {
            Section("模糊音") {
                Toggle("模糊音", isOn: $settings.fuzzyEnabled)
                if settings.fuzzyEnabled {
                    ForEach(FuzzyGroup.allCases) { group in
                        Toggle(group.label, isOn: Binding(
                            get: { settings.isFuzzyGroupEnabled(group) },
                            set: { settings.setFuzzyGroup(group, enabled: $0) }
                        ))
                    }
                }
            }

            Section("输入") {
                Toggle("简拼", isOn: $settings.jianpinEnabled)
                Picker("候选词数量", selection: $settings.candidateBarCount) {
                    Text("5").tag(5)
                    Text("8").tag(8)
                    Text("10").tag(10)
                }
                .pickerStyle(.segmented)
            }

            Section("按键反馈") {
                Toggle("按键音", isOn: $settings.keySoundEnabled)
                Toggle("按键震动", isOn: $settings.hapticsEnabled)
            }

            Section("自学习") {
                Toggle("自学习", isOn: $settings.learnEnabled)
                Button("清除学习数据", role: .destructive) {
                    showClearConfirm = true
                }
                .disabled(!learningFileExists())
                if let clearMessage {
                    Text(clearMessage)
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }

            Section("主题") {
                Picker("主题", selection: $settings.theme) {
                    Text("深色").tag("dark")
                    Text("浅色").tag("light")
                }
                .pickerStyle(.segmented)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("输入设置")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "清除学习数据？",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("清除", role: .destructive) { clearLearningData() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除共享容器里的 user-learning.json，包括你选词学到的词和自造词。键盘下次出现即生效。")
        }
    }

    private func learningFileURL() -> URL? {
        FileManager.xieJianSharedContainer?
            .appendingPathComponent("user-learning.json")
    }

    private func learningFileExists() -> Bool {
        guard let url = learningFileURL() else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// 清掉共享容器里的 user-learning.json；键盘下次出现即生效。
    private func clearLearningData() {
        guard let url = learningFileURL() else {
            clearMessage = "拿不到共享容器（App Group 不可用），没有可清除的数据。"
            return
        }
        do {
            try FileManager.default.removeItem(at: url)
            clearMessage = "已清除学习数据，键盘下次出现即生效。"
        } catch {
            clearMessage = "清除失败：\(error.localizedDescription)"
        }
    }
}
