import CoreLocation
import CoreWLAN
import Foundation
import Network

/// テザリングにつながっている間、優先 Wi-Fi が見えたら乗り換える。
///
/// - テザリングかどうかは、Wi-Fi の IP アドレスで見分ける（iPhone のインターネット共有は 172.20.10.0/28）。
///   今つながっている Wi-Fi の名前は、位置情報の許可がないと macOS が隠すため、名前には頼らない
/// - 確認するのは、ネットワークが変わったときと、テザリング中の一定間隔（家に着いて Wi-Fi が見えても、
///   接続は変わらないので、間隔での確認が要る）
/// - 切り替えは networksetup（保存済みの Wi-Fi なら、パスワードはキーチェーンから使われる）
@MainActor
final class Monitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var status = "確認中…"
    @Published var lastCheck: Date?
    @Published var lastSwitch: String?
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "enabled"); if enabled { check(reason: "有効にした") } }
    }
    @Published var preferred: [String] {
        didSet { UserDefaults.standard.set(preferred, forKey: "preferred") }
    }

    /// テザリング中に、優先 Wi-Fi を探す間隔
    let interval: TimeInterval = 60
    /// 切り替えに失敗したあと、同じことを繰り返さないための待ち時間
    let cooldown: TimeInterval = 300

    private let pathMonitor = NWPathMonitor()
    private let location = CLLocationManager()
    private var timer: Timer?
    private var lastAttempt: Date?
    private var switching = false
    /// 前回の確認でテザリング中だったか（テザリングにつないだ瞬間を見つけるため）
    private var wasTethering = false
    /// テザリングにつないだ時点で、すでに優先 Wi-Fi が見えていた（＝家でわざとつないだ）
    @Published var intentional = false
    /// この時刻まで、自動切り替えを止める
    @Published var pausedUntil: Date?

    func pause(for seconds: TimeInterval) { pausedUntil = Date().addingTimeInterval(seconds); check(reason: "手動") }
    func resume() { pausedUntil = nil; intentional = false; check(reason: "手動") }

    override init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "enabled") as? Bool ?? true
        preferred = d.stringArray(forKey: "preferred") ?? []
        super.init()
        location.delegate = self
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()  // 周りの Wi-Fi の名前を確実に読むため
        }
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.check(reason: "ネットワークが変わった") }
        }
        pathMonitor.start(queue: .main)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check(reason: "定期") }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {}

    var wifi: CWInterface? { CWWiFiClient.shared().interface() }

    /// Wi-Fi の IPv4 アドレスが、iPhone のインターネット共有の範囲か
    func isTethering() -> Bool {
        guard let name = wifi?.interfaceName, let ip = ipv4(of: name) else { return false }
        return ip.hasPrefix("172.20.10.")
    }

    func check(reason: String) {
        lastCheck = Date()
        guard let iface = wifi, iface.powerOn() else { status = "Wi-Fi がオフ"; return }
        guard isTethering() else {
            status = "テザリングではない"
            wasTethering = false
            intentional = false
            return
        }
        let justStarted = !wasTethering
        wasTethering = true
        guard enabled else { status = "テザリング中（自動切り替えはオフ）"; return }
        guard !preferred.isEmpty else { status = "テザリング中（優先 Wi-Fi が未登録）"; return }
        if let until = pausedUntil {
            if until > Date() {
                status = "テザリング中（\(until.formatted(date: .omitted, time: .shortened)) まで止めている）"
                return
            }
            pausedUntil = nil
        }
        if intentional { status = "テザリング中（家でつないだので切り替えない）"; return }
        if switching { return }
        if let t = lastAttempt, Date().timeIntervalSince(t) < cooldown, reason == "定期" { return }

        let visible: Set<String>
        do {
            visible = Set(try iface.scanForNetworks(withName: nil).compactMap { $0.ssid })
        } catch {
            status = "テザリング中（周りの Wi-Fi を読めない：\(error.localizedDescription)）"
            return
        }
        // つないだ時点で優先 Wi-Fi が見えていたら、検証などでわざとテザリングにしたとみなす。
        // 外でつないで、あとから家に着いたとき（つないだ時点では見えていない）だけ切り替える
        if justStarted && preferred.contains(where: visible.contains) {
            intentional = true
            status = "テザリング中（家でつないだので切り替えない）"
            return
        }
        guard let target = preferred.first(where: visible.contains) else {
            status = visible.isEmpty
                ? "テザリング中（周りの Wi-Fi の名前が読めない。位置情報の許可を確認）"
                : "テザリング中（優先 Wi-Fi は見えない）"
            return
        }
        switchTo(target, interface: iface.interfaceName ?? "en0")
    }

    private func switchTo(_ ssid: String, interface: String) {
        switching = true
        lastAttempt = Date()
        status = "\(ssid) に切り替え中…"
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
            p.arguments = ["-setairportnetwork", interface, ssid]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = out
            var message = ""
            do {
                try p.run()
                p.waitUntilExit()
                message = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            } catch {
                message = error.localizedDescription
            }
            // networksetup は失敗しても 0 で終わることがあるので、出力も見る
            let ok = p.terminationStatus == 0 && message.isEmpty
            let result = message
            await MainActor.run {
                self.switching = false
                let time = Date().formatted(date: .omitted, time: .shortened)
                if ok {
                    self.lastSwitch = "\(time) \(ssid) に切り替えた"
                    self.status = "\(ssid) に切り替えた"
                } else {
                    self.lastSwitch = "\(time) \(ssid) への切り替えに失敗：\(result)"
                    self.status = "切り替えに失敗（\(Int(self.cooldown / 60))分後にもう一度）"
                }
            }
        }
    }
}

func ipv4(of interface: String) -> String? {
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
    defer { freeifaddrs(ifaddr) }
    for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
        let a = ptr.pointee
        guard String(cString: a.ifa_name) == interface, let sa = a.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
            return String(cString: host)
        }
    }
    return nil
}
