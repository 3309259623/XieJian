import SwiftUI

/// 手感设置（0.2.0 起照 Lokey 手感设置的版式重做）：
/// 顶部“完全访问”状态卡 → 触感与声音 → 输入方案与文字 →
/// 外观与键位布局 → 盲打纠错与快捷手势 → 智能输入与候选增强 →
/// 输入 → 自学习 → 主题。
/// 每一行都是写简真实有的开关；九宫格/双拼/滑行/热区自适应/
/// 滑行手感校准等第二阶段功能不在这里，只在文案里提一句。
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var showClearConfirm = false
    @State private var clearMessage: String?
    @State private var keyboardAdded = false
    @State private var fullAccess = false

    var body: some View {
        List {
            // MARK: - 完全访问状态卡
            Section {
                HStack(spacing: 12) {
                    settingIcon("keyboard")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fullAccess ? "已开启「允许完全访问」" : "当前未开启「允许完全访问」")
                            .font(.headline)
                        Text("震动反馈、候选字号与输入方案切换需开启后通过本机共享目录同步至键盘；开启后依然保持物理零联网。")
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

            // MARK: - 触感与声音
            Section("触感与声音") {
                // 按键震动反馈：样式分段 + 强度滑条。
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        settingIcon("hand.tap")
                        Text("按键震动反馈")
                            .font(.headline)
                        Spacer()
                        Text("\(Int(settings.hapticIntensity * 100))%")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(12)
                    }
                    Picker("震动样式", selection: $settings.hapticStyle) {
                        Text("关闭").tag("off")
                        Text("轻柔").tag("light")
                        Text("清脆").tag("crisp")
                    }
                    .pickerStyle(.segmented)
                    if settings.hapticStyle != "off" {
                        Slider(value: $settings.hapticIntensity, in: 0...1, step: 0.05)
                    }
                }
                settingRow(icon: "delete.left", title: "退格左滑清空震动确认",
                           subtitle: "输入中左滑 ⌫ 清空待上屏拼音时给出触感确认") {
                    Toggle("", isOn: $settings.backspaceSwipeHapticEnabled)
                }
                settingRow(icon: "speaker.wave.2", title: "按键音效") {
                    Toggle("", isOn: $settings.keySoundEnabled)
                }
            } footer: {
                Text("受 iOS 系统权限限制，按键震动与音效需开启「允许完全访问」后生效。")
            }

            // MARK: - 输入方案与文字
            Section("输入方案与文字") {
                settingRow(icon: "keyboard", title: "拼音输入方案",
                           subtitle: "支持 26 键全拼；九宫格 9 键及小鹤 / 自然码 / 微软双拼第二阶段") {
                    Text("全拼（26键）")
                        .font(.subheadline)
                        .foregroundColor(Theme.secondary)
                }
                settingRow(icon: "waveform", title: "模糊音") {
                    Toggle("", isOn: $settings.fuzzyEnabled)
                }
                if settings.fuzzyEnabled {
                    ForEach(FuzzyGroup.allCases) { group in
                        Toggle(group.label, isOn: Binding(
                            get: { settings.isFuzzyGroupEnabled(group) },
                            set: { settings.setFuzzyGroup(group, enabled: $0) }
                        ))
                    }
                }
            }

            // MARK: - 外观与键位布局
            Section("外观与键位布局") {
                settingRow(icon: "textformat.size", title: "候选字号大小",
                           subtitle: "同步调节顶部候选栏与展开面板字号") {
                    Picker("候选字号", selection: $settings.candidateFontSize) {
                        Text("标准").tag("standard")
                        Text("大").tag("large")
                        Text("特大").tag("xlarge")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                }
                settingRow(icon: "text.bubble", title: "按键字符预览",
                           subtitle: "点按字母键时弹出放大气泡；关闭后仅长按选派生符号时弹出") {
                    Toggle("", isOn: $settings.keyPreviewEnabled)
                }
                settingRow(icon: "face.smiling", title: "显示左下角表情键",
                           subtitle: "关闭后隐藏底栏表情键，自动加宽空格与 123 键") {
                    Toggle("", isOn: $settings.showEmojiKey)
                }
                settingRow(icon: "circle.grid.cross", title: "空格左侧常驻标点键",
                           subtitle: "随中英文语境自动切换全角（，/。）与半角（, / .）") {
                    Picker("常驻标点", selection: $settings.spacePunctKey) {
                        Text("关闭").tag("off")
                        Text("，").tag("，")
                        Text("。").tag("。")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }

            // MARK: - 盲打纠错与快捷手势
            Section("盲打纠错与快捷手势") {
                settingRow(icon: "wand.and.stars", title: "26 键盲打邻键纠错",
                           subtitle: "按错邻键时自动纠正，如 zhonggup → 中国") {
                    Toggle("", isOn: $settings.neighborCorrectionEnabled)
                }
                settingRow(icon: "arrow.up.square", title: "首排按键上滑输入数字",
                           subtitle: "上滑 Q–P 直出数字 1–0；关闭时首排按下即刻上屏") {
                    Toggle("", isOn: $settings.swipeUpDigitsEnabled)
                }
                settingRow(icon: "arrow.left.arrow.right", title: "输入中长按空格移动拼音光标",
                           subtitle: "敲拼音时也可长按空格移编码光标") {
                    Toggle("", isOn: $settings.longPressSpaceCursorEnabled)
                }
            } footer: {
                Text("手势：输入中长按空格横滑移光标；输入中左滑 ⌫ 清空拼音；长按候选栏里的个人词可删除；下拉候选栏展开全部候选，长按 ∨ 收起键盘。")
            }

            // MARK: - 智能输入与候选增强
            Section("智能输入与候选增强") {
                settingRow(icon: "arrow.right.to.line", title: "连按两次空格输入句号",
                           subtitle: "空闲时快速双击空格自动输出句号") {
                    Toggle("", isOn: $settings.doubleSpacePeriodEnabled)
                }
                settingRow(icon: "curlybraces", title: "成对括号与引号自动闭合",
                           subtitle: "输入（、《、「等自动补全右半边") {
                    Toggle("", isOn: $settings.autoCloseBracketsEnabled)
                }
                settingRow(icon: "calendar", title: "日期与时间快捷候选",
                           subtitle: "输入 riqi / rq、shijian / sj、xingqi / xq 提供当日日期时间与星期") {
                    Toggle("", isOn: $settings.dateShortcutsEnabled)
                }
                settingRow(icon: "sparkles", title: "候选栏表情与旗帜联想",
                           subtitle: "输入情绪词或地区名时提供表情与旗帜候选（如哈哈哈 → 😂）") {
                    Toggle("", isOn: $settings.emojiSuggestionsEnabled)
                }
            }

            // MARK: - 输入
            Section("输入") {
                settingRow(icon: "textformat.abc", title: "简拼") {
                    Toggle("", isOn: $settings.jianpinEnabled)
                }
                settingRow(icon: "list.number", title: "候选词数量") {
                    Picker("候选词数量", selection: $settings.candidateBarCount) {
                        Text("5").tag(5)
                        Text("8").tag(8)
                        Text("10").tag(10)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }

            // MARK: - 自学习
            Section("自学习") {
                settingRow(icon: "brain.head.profile", title: "自学习",
                           subtitle: "记住你常选的词，往前排") {
                    Toggle("", isOn: $settings.learnEnabled)
                }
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

            // MARK: - 主题
            Section("主题") {
                Picker("主题", selection: $settings.theme) {
                    Text("液态玻璃").tag("glass")
                    Text("深色").tag("dark")
                    Text("浅色").tag("light")
                }
                .pickerStyle(.segmented)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("手感设置")
        .onAppear {
            let status = SettingsStore.keyboardStatus()
            keyboardAdded = status.added
            fullAccess = status.fullAccess
        }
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

    // MARK: - 行组件

    /// 灰底圆角小图标（Lokey 行首的图标样式）。
    private func settingIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.title3)
            .foregroundColor(.primary)
            .frame(width: 36, height: 36)
            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
            .cornerRadius(10)
    }

    /// 一行设置：图标 + 标题（+ 副标题）+ 右侧控件。
    private func settingRow<Control: View>(
        icon: String, title: String, subtitle: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            settingIcon(icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(Theme.secondary)
                }
            }
            Spacer()
            control()
        }
    }

    // MARK: - 自学习数据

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
