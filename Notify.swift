import UserNotifications
import AVFoundation
import CoreLocation

/// One audio session for recording, voice playback and the background keep-alive.
enum Audio {
    static func prepare() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        try? s.setActive(true)
    }
}

/// Local notifications. A sideloaded app cannot receive Apple push notifications, so banners come from
/// messages the running core receives (see KeepAlive for staying connected in the background).
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    func setup() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let reply = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Message")
        let read = UNNotificationAction(identifier: "read", title: "Mark as read", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: "MESSAGE", actions: [reply, read],
                                                                 intentIdentifiers: [], options: [])])
    }

    func ask() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func post(title: String, body: String, thread: String, kind: String) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default; c.threadIdentifier = thread
        c.categoryIdentifier = "MESSAGE"; c.userInfo = ["id": thread, "kind": kind]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    func remind(title: String, body: String, at date: Date, id: String = UUID().uuidString) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }

    /// If the app isn't running when a scheduled message comes due, this banner asks you to open it.
    func scheduleDue(id: UUID, chat: String, at date: Date) {
        remind(title: "Scheduled message to \(chat)", body: "Open the app to send it now.", at: date, id: id.uuidString)
    }
    func cancel(_ id: UUID) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString]) }

    func badge(_ n: Int) { UNUserNotificationCenter.current().setBadgeCount(n) { _ in } }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    /// Reply and Mark as read run against the Zalo core inside the app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let id = info["id"] as? String, let kind = info["kind"] as? String else { return }
        let path = "/api/threads/\(kind)/\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id)"
        switch response.actionIdentifier {
        case "reply":
            if let r = response as? UNTextInputNotificationResponse,
               let body = try? JSONSerialization.data(withJSONObject: ["text": r.userText]) {
                _ = await Core.shared.request("POST", path + "/messages", body: body)
            }
        case "read":
            _ = await Core.shared.request("POST", path + "/read")
        default: break
        }
    }
}

/// Optional: plays a silent loop so iOS keeps the app (and its Zalo connection) running in the background.
/// Uses more battery, and iOS may still stop the app.
final class KeepAlive {
    static let shared = KeepAlive()
    private var player: AVAudioPlayer?
    private var observing = false

    func set(_ on: Bool) {
        guard on else { player?.stop(); return }
        Audio.prepare()
        if player == nil {
            player = try? AVAudioPlayer(data: Self.silence())
            player?.numberOfLoops = -1
            player?.volume = 0
        }
        player?.play()
        if !observing {
            observing = true
            NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
                if let v = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, v == AVAudioSession.InterruptionType.ended.rawValue {
                    Audio.prepare(); self?.player?.play()
                }
            }
        }
    }

    private static func silence() -> Data {
        let n = 8000   // one second of 8-bit mono silence at 8 kHz
        func le(_ v: UInt32) -> [UInt8] { [UInt8(v & 255), UInt8((v >> 8) & 255), UInt8((v >> 16) & 255), UInt8((v >> 24) & 255)] }
        var d = Data("RIFF".utf8)
        d += le(UInt32(36 + n)); d += Data("WAVEfmt ".utf8); d += le(16)
        d += [1, 0, 1, 0]; d += le(8000); d += le(8000); d += [1, 0, 8, 0]
        d += Data("data".utf8); d += le(UInt32(n)); d += Data(repeating: 128, count: n)
        return d
    }
}

/// One-shot current location for the Location attachment.
final class Locator: NSObject, CLLocationManagerDelegate {
    static let shared = Locator()
    private let mgr = CLLocationManager()
    private var cont: CheckedContinuation<CLLocationCoordinate2D?, Never>?

    func current() async -> CLLocationCoordinate2D? {
        mgr.delegate = self
        if mgr.authorizationStatus == .notDetermined { mgr.requestWhenInUseAuthorization(); return nil }
        return await withCheckedContinuation { c in cont = c; mgr.requestLocation() }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { cont?.resume(returning: l.last?.coordinate); cont = nil }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { cont?.resume(returning: nil); cont = nil }
}
