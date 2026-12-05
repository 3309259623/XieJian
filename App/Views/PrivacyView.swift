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
                LabeledContent("版本", value: "0.3.0（build 1）")
                LabeledContent("输入方式", value: "简体中文全拼")
                Text("0.3.0 只做全拼输入：邻键纠错、日期时间候选、表情联想、快捷短语都在；语音、九宫格、双拼、滑行是第二阶段功能。")
                    .font(.footnote)
                    .foregroundColor(Theme.secondary)
            }

            // MARK: - 公开审计与官方网站
            Section {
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
            } header: {
                Text("公开审计与官方网站")
            } footer: {
                Text("点击将由系统 Safari 打开外部页面；写简主应用与键盘扩展保持 0 网络框架与 0 Socket 符号。")
            }

            // MARK: - 开源许可
            Section {
                Link(destination: URL(string: "https://github.com/rime/librime")!) {
                    licenseRow(title: "librime 1.18.0", sub: "Rime 输入法引擎 · BSD-3-Clause")
                }
                Link(destination: URL(string: "https://github.com/iDvel/rime-ice")!) {
                    licenseRow(title: "雾凇拼音 rime-ice 2026.06.30", sub: "拼音方案与词库 · GPL-3.0")
                }
                Link(destination: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!) {
                    licenseRow(title: "GNU 通用公共许可证 v3.0", sub: "GPL-3.0 全文")
                }
            } header: {
                Text("开源许可")
            } footer: {
                Text("雾凇拼音的词库与方案按 GPL-3.0 分发，写简仓库公开可查。")
            }

            // MARK: - 引擎技术规格
            Section("引擎技术规格") {
                LabeledContent("输入法内核引擎", value: "librime 1.18.0 + 雾凇拼音 2026.06.30")
                LabeledContent("内置词条", value: "1,873,609")
                LabeledContent("词典体积", value: "约 41 MB（预编译）")
                LabeledContent("内置敏感词过滤", value: "0（忠实呈现词库）")
                LabeledContent("候选排序", value: "Rime 引擎排序 + 用户词库")
                LabeledContent("音节切分", value: "Rime 拼写运算 + 词库查词")
                LabeledContent("盲打纠错", value: "邻键替换（可关）")
            }

            Section("开源引擎与词库致谢") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("雾凇拼音 rime-ice")
                        .font(.subheadline.weight(.semibold))
                    Text("拼音方案与词库，2026.06.30，GPL-3.0。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("librime")
                        .font(.subheadline.weight(.semibold))
                    Text("Rime 输入法引擎，1.18.0，BSD-3-Clause。")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }

            Section("署名说明") {
                Text("雾凇拼音的词库与方案按 GPL-3.0 分发，librime 引擎按 BSD-3-Clause 分发；各项目的许可证全文见上方链接。")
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

    /// 开源许可区的一行：图标 + 标题 + 副标题 + 右上箭头（与公开审计区写法一致）。
    private func licenseRow(title: String, sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text")
                .font(.title3)
                .foregroundColor(.primary)
                .frame(width: 36, height: 36)
                .background(Color(red: 0.93, green: 0.93, blue: 0.95))
                .cornerRadius(10)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)
                Text(sub)
                    .font(.subheadline)
                    .foregroundColor(Theme.secondary)
            }
            Spacer()
            Image(systemName: "arrow.up.forward.app")
                .foregroundColor(Theme.secondary)
        }
    }
}
