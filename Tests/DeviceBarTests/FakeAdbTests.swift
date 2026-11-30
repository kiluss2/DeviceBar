import Foundation
import Testing
@testable import DeviceBar

/// Runs the real process plumbing against a shell script standing in for adb.
struct FakeAdbTests {
    private static func makeFakeAdb() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "DeviceBarTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let script = dir.appending(path: "adb")
        try """
        #!/bin/sh
        echo "$@" >> "\(dir.path)/calls"
        case "$*" in
          "devices -l") printf 'List of devices attached\\nR5CT1234ABC device usb:1-1 model:SM_A546E transport_id:2\\nemulator-5554 device model:sdk_gphone64_arm64 transport_id:1\\nBAD1 unauthorized transport_id:3\\n\\n' ;;
          "-s R5CT1234ABC shell getprop"*) printf '14\\n34\\nTest Galaxy\\n' ;;
          "-s emulator-5554 shell getprop"*) printf '15\\n35\\nnull\\n' ;;
          "-s emulator-5554 emu avd name") printf 'Pixel_8_API_35\\nOK\\n' ;;
          "-s R5CT1234ABC exec-out screencap -p") printf '\\211PNG\\r\\n\\032\\nfake' ;;
          "-s R5CT1234ABC shell am start"*"nope"*) echo 'Error: Activity not started, unable to resolve Intent'; exit 0 ;;
          "-s R5CT1234ABC shell am start"*) echo 'Starting: Intent { act=android.intent.action.VIEW }' ;;
          *) echo "error: unknown call $*" >&2; exit 1 ;;
        esac
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return script
    }

    @Test func listsDevicesWithNames() async throws {
        let adb = try Self.makeFakeAdb()
        defer { try? FileManager.default.removeItem(at: adb.deletingLastPathComponent()) }
        let devices = try await Adb.listDevices(adb)
        #expect(devices.map(\.name) == ["Test Galaxy", "Pixel 8 API 35", "BAD1"])
        #expect(devices.map(\.osVersion) == ["14", "15", "?"])
        #expect(devices[0].sdkLevel == 34)
        #expect(devices[2].status == .unauthorized)
        #expect(devices[0].menuTitle == "Test Galaxy · Android 14 · connected")
    }

    @Test func screenshotAndOpenLink() async throws {
        let adb = try Self.makeFakeAdb()
        defer { try? FileManager.default.removeItem(at: adb.deletingLastPathComponent()) }
        let png = try await Adb.screenshot(adb, serial: "R5CT1234ABC")
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))

        try await Adb.shell(adb, serial: "R5CT1234ABC", Adb.openURLCommand("https://x.com/?a=1&b=2", package: nil))
        await #expect(throws: CommandError.self) {
            try await Adb.shell(adb, serial: "R5CT1234ABC", Adb.openURLCommand("nope://x", package: nil))
        }
        await #expect(throws: CommandError.self) {
            try await Adb.screenshot(adb, serial: "OTHER")
        }
    }
}
