import SwiftUI

/// 体验台（首页，0.2.0 起照 Lokey 体验台的版式重做）：
/// 顶部大标题 → 深色 hero 卡（图标 + 名称 + 徽章 + 启用状态 + 三格数据）
/// → 白色“实时试打台”卡（功能 chips + 试打输入框 + 提示）。
/// hero 与试打台的文案只写写简自己的功能（全拼、模糊音、简拼、自学习），
/// 不照搬 Lokey 的九宫格/双拼/滑行等写简没有的功能。
/// 本页固定浅色（照截图的浅色页 + 深色 hero + 白卡），不受主题设置影响。
struct ExperienceView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var testText = ""
    @State private var keyboardAdded = false
    @State private var fullAccess = false
    @State private var userWordCount = 0

    /// 词典词条数（雾凇拼音实数：8105 8,610 + base 542,853 + ext 339,327
    /// + tencent 981,936 + others 883 = 1,873,609 条）。
    private static let dictionaryWordCountText = "187.4万词"

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("写简 体验台")
                    .font(.largeTitle.weight(.bold))
                    .foregroundColor(.black)
                    .padding(.top, 8)

                // MARK: - 深色 hero 卡
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        // 图标：圆角方块 + “简”字（与 App 图标同一字符，不额外放图片资源）。
                        ZStack {
                            RoundedRectangle(cornerRadius: 18)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(white: 0.28), Color(white: 0.08)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing
                                    )
                                )
                            Text("简")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 64, height: 64)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("写简")
                                    .font(.title2.weight(.bold))
                                    .foregroundColor(.white)
                                badge("全拼")
                                badge("v0.3.0")
                            }
                            Text("雾凇拼音 · librime 引擎 · 离线词典 · 液态玻璃")
                                .font(.subheadline)
                                .foregroundColor(Color(white: 0.65))
                        }
                    }

                    // 启用状态
                    HStack(spacing: 12) {
                        Image(systemName: "keyboard")
                            .font(.title3)
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.10))
                            .cornerRadius(10)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(keyboardAdded ? "已在系统设置中启用 写简" : "尚未在系统设置中启用 写简")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                            Text(keyboardAdded
                                ? (fullAccess ? "已打开「允许完全访问」，自学习与用户词库可用" : "未打开「允许完全访问」，也能离线打字")
                                : "添加后无需开启「允许完全访问」即可离线打字")
                                .font(.footnote)
                                .foregroundColor(Color(white: 0.65))
                        }
                        Spacer()
                        NavigationLink(destination: SetupWizardView()) {
                            Text(keyboardAdded ? "查看状态" : "去启用")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.white)
                                .cornerRadius(16)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(16)

                    // 三格数据
                    HStack(spacing: 10) {
                        statCell(title: "基础词库", value: Self.dictionaryWordCountText, sub: "内置离线词库")
                        statCell(title: "首选命中", value: "就绪", sub: "试打即统计")
                        statCell(title: "自学习", value: "\(userWordCount) 条", sub: "个人词")
                    }
                }
                .padding(16)
                .background(Color(red: 0.07, green: 0.07, blue: 0.08))
                .cornerRadius(24)

                // MARK: - 实时试打台
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "keyboard")
                            .font(.title3)
                            .foregroundColor(.black)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("实时试打台")
                            .font(.title3.weight(.bold))
                            .foregroundColor(.black)
                    }

                    HStack(spacing: 8) {
                        chip("模糊音")
                        chip("简拼")
                        chip("自学习")
                        chip("语音即将推出")
                    }

                    TextField("点此唤起键盘试打", text: $testText)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .padding(12)
                        .background(Color(red: 0.95, green: 0.95, blue: 0.97))
                        .cornerRadius(12)

                    Text("空格上屏首选 · 长按退格连续删 · 点 ∨ 展开全部候选 · 隔音符 ' 切分音节")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(24)

                // MARK: - 快捷手势
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.draw")
                            .font(.title3)
                            .foregroundColor(.black)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        Text("快捷手势")
                            .font(.title3.weight(.bold))
                            .foregroundColor(.black)
                        Spacer()
                        Text("原生交互")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(12)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        gestureTile(
                            illustration: "空格",
                            title: "长按空格移光标",
                            sub: "长按空格滑动正文光标；输入中也可横滑改拼音")
                        gestureTile(
                            illustration: "⌫",
                            title: "左滑一键清空",
                            sub: "在退格键向左轻扫，整句重输不累手")
                        gestureTile(
                            illustration: "个人词",
                            title: "长按候选删词",
                            sub: "长按候选栏中的个人常用词或自造词即可移除")
                        gestureTile(
                            illustration: "Q¹",
                            title: "首排上滑输数字",
                            sub: "可选 Q–P 上滑输数字（手感设置里开）")
                    }
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(24)
            }
            .padding(16)
        }
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .onAppear { reload() }
    }

    private func gestureTile(illustration: String, title: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(illustration)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white)
                .cornerRadius(12)
            Text(title)
                .font(.headline)
                .foregroundColor(.black)
            Text(sub)
                .font(.footnote)
                .foregroundColor(Theme.secondary)
        }
        .padding(12)
        .background(Color(red: 0.93, green: 0.93, blue: 0.95))
        .cornerRadius(16)
    }

    // MARK: - 小组件

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.14))
            .cornerRadius(8)
    }

    private func statCell(title: String, value: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(Color(white: 0.65))
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundColor(.white)
            Text(sub)
                .font(.caption)
                .foregroundColor(Color(white: 0.65))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.08))
        .cornerRadius(16)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundColor(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
            .cornerRadius(16)
    }

    // MARK: - 数据（心跳 + 用户词数，读共享容器）

    private func reload() {
        let status = SettingsStore.keyboardStatus()
        keyboardAdded = status.added
        fullAccess = status.fullAccess
        userWordCount = SettingsStore.userWordCount()
    }
}
