import SwiftUI

struct FAQView: View {
    @EnvironmentObject private var settings: SettingsStore

    private let items: [(question: String, answer: String)] = [
        (
            "键盘不出现怎么办？",
            "先确认三件事：① 系统设置 → 通用 → 键盘 → 键盘里有没有「写简」，没有就点「添加新键盘」加上；② 在任意 App 里长按地球仪键切换到写简；③ 如果刚装好没出现，重启一次 App 或重启手机再试。主 App 首页的启用向导会实时显示添加状态。"
        ),
        (
            "完全访问有什么用？",
            "不开也能正常打字。开了之后才能用：自学习（记住你常选的词）、用户词库同步、语音输入。完全访问只影响本键盘，不影响其它 App。可以在系统设置 → 通用 → 键盘 → 键盘 → 写简里随时开关。"
        ),
        (
            "语音为什么没声音 / 不能用？",
            "语音输入是第二阶段功能，0.3.0 还没推出，键盘上也没有麦克风键。可以先在「语音输入」页里授权麦克风，功能推出后不用再走一遍授权。"
        ),
        (
            "候选词不准怎么办？",
            "多选几次你想要的词，自学习会把常用选择往前排；也可以检查「输入设置」里的模糊音开关是不是开了不该开的组（比如 h/f、r/l 只适合部分地区口音）。如果越学越偏，在「输入设置 → 自学习」里清除自造词重学。"
        ),
        (
            "怎么清除自造词？",
            "「输入设置 → 自学习 → 清除自造词」，会删掉共享容器 RimeData/custom_phrase.txt 里「# 写简用户词」标记之后你加的自造词，标记之前的雾凇自带短语不动。打字时 Rime 自动记住的选词存在键盘自己的用户词库里，不在这里清除。键盘下次出现即生效，内置词典不受影响。"
        ),
        (
            "键盘用着用着切回系统键盘了，是闪退吗？",
            "键盘扩展内存上限很严，系统内存紧张时会直接杀掉扩展、悄悄切回上一个键盘，没有崩溃提示。写简把词典放在构建时编好、运行时只做内存映射，就是为了少占内存。如果频繁发生，重启手机释放内存后再试。"
        ),
    ]

    var body: some View {
        List {
            ForEach(items, id: \.question) { item in
                DisclosureGroup(item.question) {
                    Text(item.answer)
                        .font(.subheadline)
                        .foregroundColor(Theme.secondary)
                        .padding(.top, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("常见问题")
        .navigationBarTitleDisplayMode(.inline)
    }
}
