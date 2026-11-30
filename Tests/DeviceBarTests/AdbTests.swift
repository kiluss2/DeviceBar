import Foundation
import Testing
@testable import DeviceBar

struct AdbTests {
    @Test func parsesDeviceList() {
        let text = """
        * daemon not running; starting now at tcp:5037
        * daemon started successfully
        List of devices attached
        R5CT1234ABC            device usb:1-1 product:a54xeea model:SM_A546E device:a54x transport_id:2
        emulator-5554          device product:sdk_gphone64_arm64 model:sdk_gphone64_arm64 device:emu64a transport_id:1
        0123456789ABCDEF       unauthorized usb:1-2 transport_id:3
        192.168.1.20:5555      offline transport_id:4
        ZY22ABC                no permissions (missing udev rules?); see [http://developer.android.com/tools/device.html] usb:1-3 transport_id:5

        """
        let devices = Adb.parseDeviceList(text)
        #expect(devices.map(\.id) == ["R5CT1234ABC", "emulator-5554", "0123456789ABCDEF", "192.168.1.20:5555", "ZY22ABC"])
        #expect(devices.map(\.status) == [.connected, .connected, .unauthorized, .unavailable, .unavailable])
        #expect(devices[0].name == "SM A546E")
        #expect(devices[0].platform == .android)
        #expect(!devices[0].isEmulator)
        #expect(devices[1].isEmulator)
        #expect(devices[2].name == "0123456789ABCDEF")
    }

    @Test func parsesEmptyDeviceList() {
        #expect(Adb.parseDeviceList("List of devices attached\n\n").isEmpty)
    }

    @Test func parsesInfo() {
        let info = Adb.parseInfo("15\n35\nTest Pixel\n")
        #expect(info.version == "15")
        #expect(info.sdk == 35)
        #expect(info.name == "Test Pixel")

        let unnamed = Adb.parseInfo("11\n30\nnull\n")
        #expect(unnamed.name == nil)
        #expect(unnamed.sdk == 30)
    }

    @Test func quotesForPhoneShell() {
        #expect(Adb.quote("a b") == "'a b'")
        #expect(Adb.quote("it's") == "'it'\\''s'")
    }

    @Test func buildsOpenURLCommand() {
        #expect(Adb.openURLCommand("https://x.com/?a=1&b=2", package: nil)
            == "am start -a android.intent.action.VIEW -d 'https://x.com/?a=1&b=2'")
        #expect(Adb.openURLCommand("https://x.com", package: "com.android.chrome")
            == "am start -a android.intent.action.VIEW -d 'https://x.com' -p 'com.android.chrome'")
    }

    @Test func buildsLocationCommands() {
        let set = Adb.setLocationCommand(latitude: 16.0608744, longitude: 108.2227773)
        #expect(set.hasPrefix("appops set 2000 android:mock_location allow && { "))
        #expect(set.hasSuffix("; }"))
        #expect(set.contains("cmd location providers set-test-provider-location gps --location 16.0608744,108.2227773"))
        #expect(set.contains("cmd location providers set-test-provider-enabled network true"))

        let clear = Adb.clearLocationCommand()
        #expect(clear.contains("cmd location providers remove-test-provider gps"))
        #expect(clear.hasSuffix("appops set 2000 android:mock_location default >/dev/null 2>&1; true"))
    }

    @Test func buildsTypeTextCommand() {
        #expect(Adb.typeTextCommand("hi there\r\nok's")
            == "input text 'hi'; input keyevent 62; input text 'there'; input keyevent 66; input text 'ok'\\''s'")
        #expect(Adb.typeTextCommand("Xin chào") == nil)
        #expect(Adb.typeTextCommand("emoji 🙂") == nil)
    }

    /// Output of `appops set 2000 android:mock_location allow` on an OPPO Find X8 Ultra, Android 16.
    @Test func findsTheExceptionMessageInAStackTrace() {
        let text = """

        Exception occurred while executing 'set':
        java.lang.SecurityException: uid 2000 does not have android.permission.MANAGE_APP_OPS_MODES.
        	at android.app.ContextImpl.enforce(ContextImpl.java:2493)
        	at android.os.Binder.execTransact(Binder.java:1382)
        """
        let line = Adb.errorLine(in: text)
        #expect(line == "java.lang.SecurityException: uid 2000 does not have android.permission.MANAGE_APP_OPS_MODES.")
        #expect(Adb.isAppOpsBlocked(line ?? ""))
    }

    @Test func findsErrorLines() {
        #expect(Adb.errorLine(in: "Starting: Intent { act=android.intent.action.VIEW }\nError: Activity not started, unable to resolve Intent")
            == "Error: Activity not started, unable to resolve Intent")
        #expect(Adb.errorLine(in: "Starting: Intent { act=android.intent.action.VIEW dat=https://x.com/... }") == nil)
        #expect(Adb.errorLine(in: "Warning: Activity not started, intent has been delivered to currently running top-most instance.") == nil)
    }

    @Test func locatesAdb() {
        let home = URL(filePath: "/Users/test")
        let fromEnv = Adb.locate(environment: ["ANDROID_HOME": "/sdk"], home: home) { $0 == "/sdk/platform-tools/adb" }
        #expect(fromEnv?.path == "/sdk/platform-tools/adb")
        let fromStudio = Adb.locate(environment: [:], home: home) { $0 == "/Users/test/Library/Android/sdk/platform-tools/adb" || $0 == "/opt/homebrew/bin/adb" }
        #expect(fromStudio?.path == "/Users/test/Library/Android/sdk/platform-tools/adb")
        #expect(Adb.locate(environment: [:], home: home) { _ in false } == nil)
    }
}

@MainActor
struct AutoRefreshTests {
    @Test func refreshesFastWhileAPhoneWaitsForAllow() {
        let store = DeviceStore()
        store.devices = Adb.parseDeviceList("List of devices attached\nABC device model:X\n")
        #expect(store.autoRefreshInterval == .seconds(30))
        store.devices = Adb.parseDeviceList("List of devices attached\nABC unauthorized transport_id:1\n")
        #expect(store.autoRefreshInterval == .seconds(3))
    }
}
