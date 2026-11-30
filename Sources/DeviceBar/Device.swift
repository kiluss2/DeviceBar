import Foundation

struct Device: Identifiable, Equatable, Sendable {
    enum Platform: Sendable {
        case iOS, android
    }

    enum Status: Int, Comparable, Sendable {
        case connected, available, unauthorized, unavailable

        static func < (lhs: Status, rhs: Status) -> Bool { lhs.rawValue < rhs.rawValue }

        var label: String {
            switch self {
            case .connected: "connected"
            case .available: "available"
            case .unauthorized: "allow USB debugging on the phone"
            case .unavailable: "unavailable"
            }
        }
    }

    /// UDID for an iPhone, adb serial for Android (`emulator-5554` for an emulator).
    let id: String
    let name: String
    let osVersion: String
    let model: String
    let status: Status
    var platform: Platform = .iOS
    var isEmulator = false
    /// Android API level (`ro.build.version.sdk`), 0 when unknown or on iPhone.
    var sdkLevel = 0

    var osName: String {
        platform == .iOS ? "iOS" : "Android"
    }

    /// Short noun for menu titles: "iPhone", "Android" or "Emulator".
    var kindName: String {
        switch platform {
        case .iOS: "iPhone"
        case .android: isEmulator ? "Emulator" : "Android"
        }
    }

    var menuTitle: String {
        "\(name) · \(osName) \(osVersion) · \(status.label)"
    }

    var agentReference: String {
        switch platform {
        case .iOS: "\(name) · iOS \(osVersion) · UDID \(id)"
        case .android: "\(name) · Android \(osVersion) · serial \(id)"
        }
    }

    /// Clipboard sync needs a helper on Android, see docs/android-plan.md.
    var supportsClipboard: Bool { platform == .iOS }
}
