import SwiftUI

/// 语音输入设置页——第二阶段占位页。
/// 第一版语音功能尚未推出；本页只说明方案、留一个禁用状态的开关，
/// 并允许用户现在就授权麦克风，存在设置里备用。
struct VoiceSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("语音输入第二阶段推出")
                            .font(.headline)
                            .foregroundColor(Theme.text(isDark: settings.isDark))
                        Text("第一版 0.1.0 不含语音输入。本页先把开关和权限备好，语音功能推出后不用再走一遍授权。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        Toggle("语音输入", isOn: $settings.voiceEnabled)
                            .disabled(true)
                        Text("开关当前不可用，语音推出后自动启用。")
                            .font(.footnote)
                            .foregroundColor(Theme.secondary)
                    }
                }

                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("怎么实现")
                            .font(.headline)
                            .foregroundColor(Theme.text(isDark: settings.isDark))
                        Text("键盘里藏一个 1×1 的浏览器采音，音频交给苹果端侧语音识别，识别出的文字直接上屏。不上传音频，不录音存文件，不接云端识别。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        Text("首次使用某语言的识别模型时，系统可能需要联网下载模型资源（系统管理，之后常驻）。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                }

                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("麦克风权限")
                            .font(.headline)
                            .foregroundColor(Theme.text(isDark: settings.isDark))
                        Text("语音要用麦克风。现在就可以先授权，存在设置里备用。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        MicrophonePermissionRow()
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("语音输入")
        .navigationBarTitleDisplayMode(.inline)
    }
}
