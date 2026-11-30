import AppKit
import Observation

@MainActor
@Observable
final class DeviceStore {
    private enum Key {
        static let selectedID = "selectedDeviceID"
        static let copyScreenshot = "copyScreenshot"
        static let saveScreenshot = "saveScreenshot"
        static let latitude = "latitude"
        static let longitude = "longitude"
    }

    private let defaults = UserDefaults.standard

    var devices: [Device] = []
    var busyAction: String?
    /// What the menu bar icon shows, and which frame of its animation.
    private(set) var iconState: MenuBarIconState = .idle
    private(set) var iconFrame = 0
    private var iconTimer: Task<Void, Never>?
    var log: [LogEntry] = []
    /// nil when adb is not installed; Android devices are then not listed.
    private(set) var adbURL: URL?

    var selectedID: String? {
        didSet { defaults.set(selectedID, forKey: Key.selectedID) }
    }

    var copyScreenshot: Bool {
        didSet { defaults.set(copyScreenshot, forKey: Key.copyScreenshot) }
    }

    var saveScreenshot: Bool {
        didSet { defaults.set(saveScreenshot, forKey: Key.saveScreenshot) }
    }

    var latitude: Double {
        didSet { defaults.set(latitude, forKey: Key.latitude) }
    }

    var longitude: Double {
        didSet { defaults.set(longitude, forKey: Key.longitude) }
    }

    var selectedDevice: Device? {
        devices.first { $0.id == selectedID }
    }

    var lastMessage: String {
        log.first?.text ?? "Ready"
    }

    init() {
        defaults.register(defaults: [
            Key.copyScreenshot: true,
            Key.saveScreenshot: true,
            Key.latitude: 16.0608744,
            Key.longitude: 108.2227773
        ])
        selectedID = defaults.string(forKey: Key.selectedID)
        copyScreenshot = defaults.bool(forKey: Key.copyScreenshot)
        saveScreenshot = defaults.bool(forKey: Key.saveScreenshot)
        latitude = defaults.double(forKey: Key.latitude)
        longitude = defaults.double(forKey: Key.longitude)
    }

    func startAutoRefresh() async {
        while !Task.isCancelled {
            await refreshDevices(quiet: true)
            try? await Task.sleep(for: autoRefreshInterval)
        }
    }

    /// Every 30 s, or every 3 s while a phone waits on the "Allow USB debugging?" prompt, so it
    /// turns connected soon after Allow is tapped.
    var autoRefreshInterval: Duration {
        devices.contains { $0.status == .unauthorized } ? .seconds(3) : .seconds(30)
    }

    /// Returns false when the iPhone or the Android list could not be read.
    @discardableResult
    func refreshDevices(quiet: Bool = false) async -> Bool {
        // A missing Xcode must not hide Android devices, and a missing adb must not hide iPhones.
        adbURL = Adb.locate()
        let adb = adbURL
        async let iPhones = Self.capture { try await DeviceCtl.listDevices() }
        async let androids = Self.capture { () async throws -> [Device] in
            guard let adb else { return [] }
            return try await Adb.listDevices(adb)
        }

        var found: [Device] = []
        var notes: [String] = []
        for (source, result) in [("iPhone", await iPhones), ("Android", await androids)] {
            switch result {
            case .success(let list): found += list
            case .failure(let error):
                notes.append("\(source) list failed: \(error.localizedDescription)")
            }
        }
        devices = found.sorted { ($0.status, $0.name) < ($1.status, $1.name) }
        if selectedDevice == nil {
            selectedID = devices.first { $0.status == .connected }?.id ?? devices.first?.id
        }
        for note in notes { record(note, isError: true) }
        if !quiet {
            record("Refreshed: \(devices.count) devices" + (adb == nil ? " (adb not found, Android devices hidden)" : ""))
        }
        return notes.isEmpty
    }

    /// Installs adb with Homebrew, or opens the platform-tools download page when there is no Homebrew.
    func installAdb() {
        guard busyAction == nil else {
            record("Busy: \(busyAction ?? "")", isError: true)
            return
        }
        guard let brew = Homebrew.locate() else {
            NSWorkspace.shared.open(Homebrew.platformToolsPage)
            record("Homebrew not found: opened the platform-tools download page in the browser")
            return
        }
        busyAction = "Installing adb"
        showIcon(.busy(.working))
        Task {
            defer { busyAction = nil }
            do {
                try await Homebrew.installPlatformTools(brew)
                await refreshDevices(quiet: true)
                if let adbURL {
                    record("Installed adb at \(adbURL.path); Android devices with USB debugging on now show up")
                    showIcon(.success)
                } else {
                    record("brew finished but adb is still not found", isError: true)
                    showIcon(.failure)
                }
            } catch {
                record("Installing adb failed: \(error.localizedDescription)", isError: true)
                showIcon(.failure)
                NSSound.beep()
            }
        }
    }

    func copyDeviceReference() {
        guard let device = selectedDevice else {
            record("No device selected", isError: true)
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(device.agentReference, forType: .string)
        record("Copied: \(device.agentReference)")
        if busyAction == nil { showIcon(.success) }
    }

    /// The Refresh Devices row: spins the icon, unlike the silent 30 s refresh.
    func refreshDevicesFromMenu() async {
        let animate = busyAction == nil && iconState == .idle
        if animate { showIcon(.busy(.working)) }
        let succeeded = await refreshDevices()
        if animate { showIcon(succeeded ? .success : .failure) }
    }

    func takeScreenshot() {
        perform("Screenshot", icon: .capture) { device in
            guard self.copyScreenshot || self.saveScreenshot else {
                return "Neither Copy nor Save is ticked"
            }
            let temp = FileManager.default.temporaryDirectory.appending(path: "DeviceBar-shot-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: temp) }
            let data: Data
            switch device.platform {
            case .iOS:
                try await DeviceCtl.check(["device", "capture", "screenshot", "--device", device.id, "--destination", temp.path])
                data = try Data(contentsOf: temp)
            case .android:
                data = try await Adb.screenshot(try self.adb(), serial: device.id)
            }

            var done: [String] = []
            if self.copyScreenshot {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(data, forType: .png)
                done.append("copied")
            }
            if self.saveScreenshot {
                let stamp = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .current))
                let file = URL.downloadsDirectory.appending(path: "\(device.name) \(stamp).png")
                try data.write(to: file)
                done.append("saved \(file.lastPathComponent)")
            }
            return "Screenshot of \(device.name): \(done.joined(separator: ", "))"
        }
    }

    /// Opens the Mac clipboard's link on the device. `appID` is a bundle id on iPhone, a package
    /// name on Android; nil on Android lets the phone pick its default app for the link.
    func openClipboardLink(appID: String?, appName: String) {
        perform("Open link in \(appName)", icon: .send) { device in
            let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let url = URL(string: text), url.scheme != nil else {
                throw CommandError(message: "The Mac clipboard holds no link")
            }
            switch device.platform {
            case .iOS:
                try await DeviceCtl.check(["device", "process", "launch", "--device", device.id, "--payload-url", url.absoluteString, appID ?? "com.apple.mobilesafari"])
            case .android:
                try await Adb.shell(try self.adb(), serial: device.id, Adb.openURLCommand(url.absoluteString, package: appID))
            }
            return "Opened in \(appName) on \(device.name): \(url.absoluteString)"
        }
    }

    /// Android has no clipboard access over adb, so this types the text into the focused field.
    func typeClipboardOnDevice() {
        perform("Type Mac clipboard", icon: .send) { device in
            guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
                throw CommandError(message: "The Mac clipboard holds no text")
            }
            guard let command = Adb.typeTextCommand(text) else {
                throw CommandError(message: "adb can only type plain ASCII text (no accents, emoji or other scripts)")
            }
            try await Adb.shell(try self.adb(), serial: device.id, command)
            return "Typed \(text.count) chars into the focused field on \(device.name)"
        }
    }

    func pushClipboardToDevice() {
        perform("Mac clipboard → iPhone", icon: .send) { device in
            try Self.requireClipboard(device)
            let pasteboard = NSPasteboard.general
            if let text = pasteboard.string(forType: .string) {
                try await DeviceCtl.check(
                    ["device", "pasteboard", "copy", "--device", device.id, "--type", "public.utf8-plain-text"],
                    stdin: Data(text.utf8)
                )
                return "Sent text (\(text.count) chars) to \(device.name)"
            }
            if let png = Self.pngData(from: pasteboard) {
                try await DeviceCtl.check(["device", "pasteboard", "copy", "--device", device.id, "--type", "public.png"], stdin: png)
                return "Sent image to \(device.name)"
            }
            throw CommandError(message: "The Mac clipboard is empty or not text/image")
        }
    }

    func pullClipboardFromDevice() {
        perform("iPhone clipboard → Mac", icon: .receive) { device in
            try Self.requireClipboard(device)
            let info = try await DeviceCtl.check(["device", "pasteboard", "info", "--device", device.id])
            let types = String(decoding: info.stdout, as: UTF8.self) + info.stderr
            let pasteboard = NSPasteboard.general

            for imageType in ["public.png", "public.jpeg", "public.heic"] where types.contains(imageType) {
                let output = try await DeviceCtl.check(["device", "pasteboard", "paste", "--device", device.id, "--type", imageType])
                guard let image = NSImage(data: output.stdout) else { continue }
                pasteboard.clearContents()
                pasteboard.writeObjects([image])
                return "Copied image from \(device.name) to the Mac clipboard"
            }

            let output = try await DeviceCtl.check(["device", "pasteboard", "paste", "--device", device.id])
            let text = String(decoding: output.stdout, as: UTF8.self)
            guard !text.isEmpty else { throw CommandError(message: "The clipboard on \(device.name) is empty") }
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return "Copied text (\(text.count) chars) from \(device.name)"
        }
    }

    func simulateLocation() {
        let latitude = latitude
        let longitude = longitude
        perform("Simulate location", icon: .location) { device in
            switch device.platform {
            case .iOS:
                try await DeviceCtl.check([
                    "device", "simulate", "location", "coordinate", "--device", device.id,
                    "--latitude", String(latitude), "--longitude", String(longitude)
                ])
            case .android:
                try await self.androidLocation(device, Adb.setLocationCommand(latitude: latitude, longitude: longitude))
            }
            return "\(device.name) is now at \(latitude), \(longitude)"
        }
    }

    func clearLocation() {
        perform("Clear simulated location", icon: .location) { device in
            switch device.platform {
            case .iOS:
                try await DeviceCtl.check(["device", "simulate", "location", "clear", "--device", device.id])
            case .android:
                try await self.androidLocation(device, Adb.clearLocationCommand())
            }
            return "\(device.name) is back to its real location"
        }
    }

    /// `cmd location providers` arrived with Android 12; older phones answer "Unknown command".
    private func androidLocation(_ device: Device, _ command: String) async throws {
        do {
            try await Adb.shell(try adb(), serial: device.id, command)
        } catch let error as CommandError where error.message.contains("Unknown command") || error.message.contains("No shell command") {
            throw CommandError(message: "Android \(device.osVersion) cannot mock location over adb (needs Android 12 or newer)")
        } catch let error as CommandError where Adb.isAppOpsBlocked(error.message) {
            throw CommandError(message: "\(device.name) blocks adb from mocking location. Some phones have a Developer options switch "
                + "(older ColorOS: Disable permission monitoring; Xiaomi: USB debugging (Security settings)); ColorOS 16 has none")
        }
    }

    private func adb() throws -> URL {
        guard let adbURL else { throw CommandError(message: "adb not found (install Android platform-tools)") }
        return adbURL
    }

    private func perform(_ name: String, icon: IconActivity, _ work: @escaping @MainActor (Device) async throws -> String) {
        guard busyAction == nil else {
            record("Busy: \(busyAction ?? "")", isError: true)
            return
        }
        guard let device = selectedDevice else {
            record("No device selected", isError: true)
            return
        }
        busyAction = name
        showIcon(.busy(icon))
        Task {
            defer { busyAction = nil }
            do {
                record(try await work(device))
                showIcon(.success)
            } catch {
                record("\(name) failed: \(error.localizedDescription)", isError: true)
                showIcon(.failure)
                NSSound.beep()
            }
        }
    }

    /// Switches the menu bar icon and runs its animation clock until the state settles back to idle.
    private func showIcon(_ state: MenuBarIconState) {
        iconTimer?.cancel()
        iconState = state
        iconFrame = 0
        guard state != .idle else { return }
        iconTimer = Task { [weak self] in
            let tick = Duration.milliseconds(1000 / MenuBarIconState.framesPerSecond)
            while !Task.isCancelled {
                try? await Task.sleep(for: tick)
                guard !Task.isCancelled, let self else { return }
                self.iconFrame += 1
                if let end = self.iconState.endFrame, self.iconFrame >= end {
                    self.iconState = .idle
                    self.iconFrame = 0
                    return
                }
            }
        }
    }

    private func record(_ text: String, isError: Bool = false) {
        log.insert(LogEntry(text: text, isError: isError), at: 0)
        if log.count > 50 { log.removeLast(log.count - 50) }
    }

    private static func requireClipboard(_ device: Device) throws {
        guard device.supportsClipboard else {
            throw CommandError(message: "Clipboard sync with \(device.kindName) is not supported yet")
        }
    }

    private static func capture<T: Sendable>(_ body: @Sendable () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await body()) } catch { return .failure(error) }
    }

    private static func pngData(from pasteboard: NSPasteboard) -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard let tiff = pasteboard.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
