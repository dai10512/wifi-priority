import ServiceManagement
import SwiftUI

@main
struct WiFiPriorityApp: App {
    @StateObject private var monitor = Monitor()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(monitor: monitor)
        } label: {
            // OS の Wi-Fi のアイコンと見分けがつくように、丸で囲んだ記号にする
            // MenuBarExtra は SwiftUI の大きさの指定を無視するので、NSImage で大きめに描く
            Image(nsImage: menuIcon(monitor.iconName))
        }
        Window("優先 Wi-Fi", id: "settings") {
            SettingsView(monitor: monitor)
        }
        .windowResizability(.contentSize)
    }
}

func menuIcon(_ name: String) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
    let image = NSImage(systemSymbolName: name, accessibilityDescription: "Wi-Fi 優先")?
        .withSymbolConfiguration(config) ?? NSImage()
    image.isTemplate = true  // ダークモードでも、メニューバーの色に合わせる
    return image
}

extension Monitor {
    var isTetheringNow: Bool { status.hasPrefix("テザリング中") }

    /// 🏠 ふだん（家の Wi-Fi など）／🔗 テザリング中（見張っている）／⏸ 止めている・家でわざとつないだ
    var iconName: String {
        if !isTetheringNow { return "house.circle.fill" }
        if pausedUntil != nil || intentional || !enabled { return "pause.circle.fill" }
        return "personalhotspot.circle.fill"
    }
}

struct MenuContent: View {
    @ObservedObject var monitor: Monitor
    @Environment(\.openWindow) private var openWindow
    @State private var loginItem = SMAppService.mainApp.status == .enabled

    var body: some View {
        Text(monitor.status)
        if let t = monitor.lastCheck {
            Text("最後の確認：\(t.formatted(date: .omitted, time: .standard))")
        }
        if let s = monitor.lastSwitch {
            Text("最後の切り替え：\(s)")
        }
        Divider()
        Button("今すぐ確認") { monitor.check(reason: "手動") }
        Toggle("自動で切り替える", isOn: $monitor.enabled)
        if monitor.pausedUntil != nil || monitor.intentional {
            Button("止めるのをやめて、今すぐ確認") { monitor.resume() }
        } else {
            Button("1時間止める") { monitor.pause(for: 3600) }
        }
        Button("優先 Wi-Fi を編集…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }
        Toggle("ログイン時に起動", isOn: Binding(
            get: { loginItem },
            set: { on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {}
                loginItem = SMAppService.mainApp.status == .enabled
            }
        ))
        Divider()
        Button("終了") { NSApp.terminate(nil) }
    }
}

struct SettingsView: View {
    @ObservedObject var monitor: Monitor
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("テザリング中に、ここにある Wi-Fi が見えたら切り替えます。上にあるものほど優先します。1行に1つ書いてください。")
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(height: 120)
                .border(Color.secondary.opacity(0.4))
            HStack {
                Spacer()
                Button("保存") {
                    monitor.preferred = text.split(whereSeparator: \.isNewline)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                    monitor.check(reason: "手動")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 360)
        .onAppear { text = monitor.preferred.joined(separator: "\n") }
    }
}
