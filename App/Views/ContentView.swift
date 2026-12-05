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

/// App 根视图：底部液态玻璃 Tab 栏 + 四个一级页面。
/// 体验台（照 Lokey 体验台的版式）、手感设置、词库数据、隐私与安全。
/// 启用向导、语音输入、常见问题仍在：启用向导由体验台 hero 卡的“去启用”进，
/// 语音与常见问题在“关于”页里。
struct ContentView: View {
    @EnvironmentObject private var settings: SettingsStore

    @State private var selectedTab = 0
    @State private var path = NavigationPath()

    private let tabs: [(title: String, icon: String)] = [
        ("体验台", "keyboard"),
        ("手感设置", "slider.horizontal.3"),
        ("词库数据", "book"),
        ("隐私与安全", "shield.checkmark"),
    ]

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottom) {
                Group {
                    switch selectedTab {
                    case 0: ExperienceView()
                    case 1: SettingsView()
                    case 2: UserWordsView()
                    case 3: PrivacyView()
                    default: ExperienceView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Tab 栏浮在内容上：内容底部留出位置，推入子页时 Tab 栏隐藏、留白取消。
                .padding(.bottom, path.isEmpty ? 84 : 0)

                if path.isEmpty {
                    glassTabBar
                }
            }
            .navigationBarHidden(selectedTab == 0 && path.isEmpty)
            .preferredColorScheme(settings.isDark ? .dark : .light)
        }
    }

    /// 底部液态玻璃 Tab 栏：超薄材质胶囊，选中项有灰色 pill 底。
    private var glassTabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                Button {
                    selectedTab = index
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tabs[index].icon)
                            .font(.system(size: 20, weight: .semibold))
                        Text(tabs[index].title)
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundColor(selectedTab == index ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        selectedTab == index
                            ? Color.primary.opacity(0.08) : Color.clear
                    )
                    .clipShape(Capsule())
                }
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}
