import Foundation
import Testing
@testable import DeviceBar

/// Talks to the devices plugged into this Mac. Opt in with `DEVICEBAR_LIVE=1 swift test`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["DEVICEBAR_LIVE"] == "1"))
struct LiveDeviceTests {
    @Test func listsIPhones() async throws {
        let devices = try await DeviceCtl.listDevices()
        for device in devices { print("iPhone:", device.menuTitle) }
        #expect(devices.allSatisfy { $0.platform == .iOS })
    }

    @Test(.enabled(if: Adb.locate() != nil)) func listsAndroidDevices() async throws {
        let devices = try await Adb.listDevices(try #require(Adb.locate()))
        for device in devices { print("Android:", device.menuTitle) }
        #expect(devices.allSatisfy { $0.platform == .android })
    }

    /// Sets then clears a mock location on one phone: `DEVICEBAR_ANDROID_SERIAL=<serial>`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DEVICEBAR_ANDROID_SERIAL"] != nil))
    func setsAndClearsLocation() async throws {
        let adb = try #require(Adb.locate())
        let serial = try #require(ProcessInfo.processInfo.environment["DEVICEBAR_ANDROID_SERIAL"])
        do {
            try await Adb.shell(adb, serial: serial, Adb.setLocationCommand(latitude: 16.0608744, longitude: 108.2227773))
            print("set: ok")
        } catch {
            print("set failed:", error.localizedDescription)
        }
        try await Adb.shell(adb, serial: serial, Adb.clearLocationCommand())
        print("clear: ok")
    }
}
