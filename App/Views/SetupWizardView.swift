import AVFoundation
import SwiftUI

/// 键盘扩展每次出现时写进 App Group 共享容器的心跳文件 heartbeat.json：
/// {"lastSeen": ISO8601, "hasFullAccess": Bool, "version": String}
/// 有心跳文件 = 键盘已添加过；hasFullAccess = 完全访问状态。
private struct Heartbeat: Decodable {
    let lastSeen: Date
    let hasFullAccess: Bool
    let version: String

    enum CodingKeys: String, CodingKey {
        case lastSeen, hasFullAccess, version
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lastSeenString = try container.decode(String.self, forKey: .lastSeen)
        guard let date = ISO8601Date.parse(lastSeenString) else {
            throw DecodingError.dataCorruptedError(
                forKey: .lastSeen, in: container,
                debugDescription: "lastSeen 不是合法的 ISO8601 时间：\(lastSeenString)")
        }
        self.lastSeen = date
        self.hasFullAccess = try container.decode(Bool.self, forKey: .hasFullAccess)
        self.version = try container.decode(String.self, forKey: .version)
    }
}

/// ISO8601 解析：先试带毫秒的，再试不带毫秒的（键盘写哪种都能读）。
enum ISO8601Date {
    static func parse(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }

    static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

/// 麦克风权限（部署目标 iOS 16；AVAudioApplication 是 iOS 17+ 才有的，
/// 这里统一用 AVCaptureDevice 的音频权限 API，iOS 16 可用）。
enum MicrophonePermission {
    static func status() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .audio)
    }

    static func statusText(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "已授权"
        case .denied: return "已拒绝，去系统设置里打开"
        case .restricted: return "受限制（系统策略）"
        case .notDetermined: return "尚未授权"
        @unknown default: return "未知"
        }
    }

    static func request(completion: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async { completion(granted) }
        }
    }
}

/// 麦克风权限行：状态 + 请求权限按钮（SetupWizardView 与 VoiceSettingsView 共用）。
struct MicrophonePermissionRow: View {
    @State private var status: AVAuthorizationStatus = MicrophonePermission.status()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("麦克风权限")
                    .font(.subheadline)
                Spacer()
                Text(MicrophonePermission.statusText(status))
                    .font(.subheadline)
                    .foregroundColor(status == .authorized ? .green : Theme.secondary)
            }
            if status != .authorized {
                Button("请求麦克风权限") {
                    MicrophonePermission.request { _ in
                        status = MicrophonePermission.status()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.accent)
            }
        }
        .onAppear { status = MicrophonePermission.status() }
    }
}

struct SetupWizardView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var heartbeat: Heartbeat?
    @State private var micStatus: AVAuthorizationStatus = MicrophonePermission.status()

    /// 距上次出现超过 7 天，显示“较久未使用”。
    private var isStale: Bool {
        guard let lastSeen = heartbeat?.lastSeen else { return false }
        return Date().timeIntervalSince(lastSeen) > 7 * 24 * 60 * 60
    }

    private var keyboardAdded: Bool { heartbeat != nil }
    private var fullAccess: Bool { heartbeat?.hasFullAccess ?? false }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 第 1 步：添加键盘
                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        stepHeader(number: 1, title: "添加键盘",
                                   done: keyboardAdded,
                                   statusText: keyboardAdded
                                        ? (isStale ? "已添加（较久未使用）" : "已添加")
                                        : "尚未添加键盘，去设置里添加")
                        Text("打开系统设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → 选择「写简」。添加后回到任意 App，长按地球仪切换到写简。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        Button("打开系统设置") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Theme.accent)
                    }
                }

                // 第 2 步：允许完全访问
                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        stepHeader(number: 2, title: "允许完全访问",
                                   done: fullAccess,
                                   statusText: keyboardAdded
                                        ? (fullAccess ? "已打开" : "未打开")
                                        : "先完成第 1 步")
                        Text("在系统设置 → 通用 → 键盘 → 键盘 → 写简里，打开「允许完全访问」。不开也能打字，但自学习、用户词库同步和语音输入都不可用。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                    }
                }

                // 第 3 步：授权麦克风
                Card(isDark: settings.isDark) {
                    VStack(alignment: .leading, spacing: 10) {
                        stepHeader(number: 3, title: "授权麦克风",
                                   done: micStatus == .authorized,
                                   statusText: MicrophonePermission.statusText(micStatus))
                        Text("语音输入是第二阶段功能，现在授权只是提前备好，语音推出后不用再走一遍。")
                            .font(.subheadline)
                            .foregroundColor(Theme.secondary)
                        MicrophonePermissionRow()
                    }
                }

                if let heartbeat {
                    Text("键盘上次出现：\(heartbeat.lastSeen, style: .relative)前 · 键盘版本 \(heartbeat.version)")
                        .font(.footnote)
                        .foregroundColor(Theme.secondary)
                }
            }
            .padding(16)
        }
        .background(Theme.background(isDark: settings.isDark))
        .navigationTitle("启用向导")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("刷新状态") { reload() }
            }
        }
        .onAppear { reload() }
    }

    private func reload() {
        micStatus = MicrophonePermission.status()
        heartbeat = Self.loadHeartbeat()
    }

    /// 读共享容器里的 heartbeat.json；读不到 = 尚未添加键盘。
    private static func loadHeartbeat() -> Heartbeat? {
        guard let container = FileManager.xieJianSharedContainer else { return nil }
        let url = container.appendingPathComponent("heartbeat.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Heartbeat.self, from: data)
    }

    private func stepHeader(number: Int, title: String, done: Bool, statusText: String) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(done ? Color.green : Theme.secondary.opacity(0.35))
                    .frame(width: 26, height: 26)
                if done {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                } else {
                    Text("\(number)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                }
            }
            Text(title)
                .font(.headline)
                .foregroundColor(Theme.text(isDark: settings.isDark))
            Spacer()
            Text(statusText)
                .font(.subheadline)
                .foregroundColor(done ? .green : Theme.secondary)
        }
    }
}
