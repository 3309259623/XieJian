import SwiftUI

/// 隐私与安全（0.2.0 起照 Lokey 隐私与安全页重做，原 AboutView）：
/// 公开审计与官方网站 → 引擎技术规格 → 开源数据与算法致谢 →
/// 署名说明 → 隐私声明 → 更多。
/// 0 网络框架与 0 Socket 符号是实测结论：App / Keyboard / Engine
/// 的 Swift 源码里没有 URLSession、Network 框架、socket 调用
/// 和 WKWebView（2026-12-06 grep 验证）。
struct PrivacyView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        List {
            Section("写简") {
                LabeledContent("版本", value: "0.2.0（build 1）")
                LabeledContent("输入方式", value: "简体中文全拼")
                Text("0.2.0 只做全拼输入：邻键纠错、日期时间候选、表情联想、快捷短语都在；语音、九宫格、双拼、滑行是第二阶段功能。")
                    .font(.footnote)
                    .foregroundColor(Theme.secondary)
            }

            // MARK: - 公开审计与官方网站
            Section("公开审计与官方网站") {
                Link(destination: URL(string: "https://github.com/3309259623/XieJian")!) {
                    HStack(spacing: 12) {
                        Image(systemName: "link")
                            .font(.title3)
                            .foregroundColor(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                            .cornerRadius(10)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("GitHub 公开仓库")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("github.com/3309259623/XieJian · 查看权限隐私清单、引擎源码与词典构建脚本")
                                .font(.subheadline)
                                .foregroundColor(Theme.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.forward.app")
                            .foregroundColor(Theme.secondary)
                    }
                }
            } footer: {
                Text("点击将由系统 Safari 打开外部页面；写简主应用与键盘扩展保持 0 网络框架与 0 Socket 符号。")
            }

            // MARK: - 引擎技术规格
            Section("引擎技术规格") {
                LabeledContent("输入法内核引擎", value: "写简引擎（自研）")
                LabeledContent("词典加载机制", value: "只读零拷贝 mmap")
                LabeledContent("内置词条", value: "99,558")
                LabeledContent("词典体积", value: "3.5 MB")
                LabeledContent("内置敏感词过滤", value: "0（忠实呈现词库）")
                LabeledContent("候选排序", value: "词频 + 自学习 + 二元组")
                LabeledContent("音节切分", value: "Beam 搜索")
                LabeledContent("盲打纠错", value: "邻键替换（可关）")
            }

            Section("开源数据与算法致谢") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CC-CEDICT")
                        .font(.subheadline.weight(.semibold))
                    Text("词条底料，约 12.5 万条，CC BY-SA 4.0。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("wordfreq 中文词频")
                        .font(.subheadline.weight(.semibold))
                    Text("词频底料，整合了 SUBTLEX-CH 等来源，CC BY-SA 4.0。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("SUBTLEX-CH")
                        .font(.subheadline.weight(.semibold))
                    Text("基于影视字幕语料的汉语词频数据库，Cai & Brysbaert（2010），PLOS ONE。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }

            Section("署名说明") {
                Text("编译后的词典数据以 CC BY-SA 4.0 分发。输入法代码是我们自己的，不受词典数据许可证传染；数据与代码的许可证分开，仓库 Data/LICENSES/ 里放许可证全文。")
                    .font(.footnote)
                    .foregroundColor(Theme.secondary)
            }

            Section("隐私声明") {
                Text("输入内容只存本机，不联网、不上传。用户词库与学习数据只写 App Group 共享容器，可一键清除。语音识别也是端侧识别，不上传音频。")
                    .font(.footnote)
                    .foregroundColor(Theme.secondary)
            }

            Section("更多") {
                NavigationLink(destination: VoiceSettingsView()) {
                    Text("语音输入")
                }
                NavigationLink(destination: FAQView()) {
                    Text("常见问题")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.949, green: 0.949, blue: 0.969))
        .navigationTitle("隐私与安全")
    }
}
