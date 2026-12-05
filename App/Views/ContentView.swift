import SwiftUI

// MARK: - 主题色（照 Muse App 的深色风）

enum Theme {
    /// 页面背景：深色纯黑 #000000，浅色 #F2F2F7。
    static func background(isDark: Bool) -> Color {
        isDark ? Color.black : Color(red: 0.949, green: 0.949, blue: 0.969)
    }

    /// 卡片背景：深色 #1C1C1E，浅色白 #FFFFFF。
    static func card(isDark: Bool) -> Color {
        isDark ? Color(red: 0.110, green: 0.110, blue: 0.118)
            : Color.white
    }

    /// 正文：深色 #E5E5E7，浅色近黑。
    static func text(isDark: Bool) -> Color {
        isDark ? Color(red: 0.898, green: 0.898, blue: 0.906)
            : Color(red: 0.110, green: 0.110, blue: 0.118)
    }

    /// 次要文字 #8E8E93（深浅通用）。
    static let secondary = Color(red: 0.557, green: 0.557, blue: 0.576)

    /// 蓝色点缀 #0A84FF。
    static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)
}

/// 深灰圆角卡片（圆角 16pt）。
struct Card<Content: View>: View {
    let isDark: Bool
    let content: Content

    init(isDark: Bool, @ViewBuilder content: () -> Content) {
        self.isDark = isDark
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card(isDark: isDark))
            .cornerRadius(16)
    }
}

/// 首页导航行：标题 + 副标题 + 右箭头。
struct MenuRow: View {
    let isDark: Bool
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(Theme.text(isDark: isDark))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(Theme.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.secondary)
        }
        .contentShape(Rectangle())
    }
}

struct ContentView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    NavigationLink(destination: SetupWizardView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "启用向导",
                                subtitle: "添加键盘、打开完全访问、授权麦克风"
                            )
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(destination: SettingsView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "输入设置",
                                subtitle: "模糊音、简拼、候选词、按键反馈、主题"
                            )
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(destination: VoiceSettingsView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "语音输入",
                                subtitle: "第二阶段推出，可先授权麦克风备用"
                            )
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(destination: UserWordsView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "用户词库",
                                subtitle: "查看、删除、新增自造词"
                            )
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(destination: AboutView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "关于",
                                subtitle: "版本、数据来源与许可证、隐私声明"
                            )
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(destination: FAQView()) {
                        Card(isDark: settings.isDark) {
                            MenuRow(
                                isDark: settings.isDark,
                                title: "常见问题",
                                subtitle: "键盘不出现、完全访问、候选词不准"
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(Theme.background(isDark: settings.isDark))
            .navigationTitle("写简")
            .preferredColorScheme(settings.isDark ? .dark : .light)
        }
    }
}
