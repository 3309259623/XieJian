import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        List {
            Section("写简") {
                LabeledContent("版本", value: "0.1.0（build 1）")
                LabeledContent("输入方式", value: "简体中文全拼")
                Text("第一版只做全拼输入。语音、双拼、五笔、联想与按键纠错是第二阶段功能。")
                    .font(.footnote)
                    .foregroundColor(Theme.secondary)
            }

            Section("数据来源与许可证") {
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
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}
