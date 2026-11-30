import Foundation

/// Thin async wrapper over Android's `adb`; every call runs one child process.
/// Everything here works with adb alone, nothing is installed on the phone.
enum Adb {
    /// The shell user's uid on Android; `cmd location` checks the mock-location app op against it.
    static let shellUID = "2000"
    /// Mock both providers so apps reading either one (or the fused provider, which mixes them) move.
    static let mockProviders = ["gps", "network"]

    /// A Mac app started from Finder gets no shell PATH, so look in the usual install places.
    static func locate(environment: [String: String] = ProcessInfo.processInfo.environment,
                       home: URL = FileManager.default.homeDirectoryForCurrentUser,
                       isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> URL? {
        var candidates: [String] = []
        for key in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] {
            if let sdk = environment[key], !sdk.isEmpty { candidates.append("\(sdk)/platform-tools/adb") }
        }
        candidates += [
            home.appending(path: "Library/Android/sdk/platform-tools/adb").path,
            "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb"
        ]
        return candidates.first(where: isExecutable).map { URL(filePath: $0) }
    }

    // MARK: Running

    @discardableResult
    static func check(_ adb: URL, _ arguments: [String]) async throws -> ProcessRunner.Output {
        let output = try await ProcessRunner.run(adb, arguments)
        // `am` and `cmd` can exit 0 yet print an error, and a Java exception ends with its stack
        // trace, so look for the error line before falling back to the last line.
        if let line = errorLine(in: output.text) { throw CommandError(message: line) }
        guard output.status == 0 else {
            throw CommandError(message: ProcessRunner.lastLine(of: output.text) ?? "adb exit \(output.status)")
        }
        return output
    }

    @discardableResult
    static func shell(_ adb: URL, serial: String, _ command: String) async throws -> ProcessRunner.Output {
        try await check(adb, ["-s", serial, "shell", command])
    }

    /// First line that reports a failure from `am`, `cmd` or `appops`, if any.
    /// The line that says what failed: a Java exception's message (`java.lang.SecurityException: …`)
    /// first, else an `Error…` / `Unknown command` line from `am`, `cmd` or `appops`.
    static func errorLine(in text: String) -> String? {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.first { $0.hasPrefix("java.") && $0.contains("Exception: ") }
            ?? lines.first { line in
                line.hasPrefix("Error") || line.hasPrefix("Exception occurred")
                    || line.hasPrefix("Unknown command") || line.hasPrefix("No shell command implementation")
            }
    }

    // MARK: Devices

    static func listDevices(_ adb: URL) async throws -> [Device] {
        let output = try await ProcessRunner.check(adb, ["devices", "-l"])
        var devices: [Device] = []
        for entry in parseDeviceList(String(decoding: output.stdout, as: UTF8.self)) {
            guard entry.status == .connected else {
                devices.append(entry)
                continue
            }
            // A phone that stops answering mid-refresh keeps its `adb devices` line rather than vanishing.
            if let info = try? await shell(adb, serial: entry.id, infoCommand) {
                let parsed = parseInfo(String(decoding: info.stdout, as: UTF8.self))
                var name = parsed.name ?? entry.name
                if entry.isEmulator, let avd = try? await check(adb, ["-s", entry.id, "emu", "avd", "name"]),
                   let avdName = String(decoding: avd.stdout, as: UTF8.self).split(separator: "\n").first {
                    name = avdName.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: " ")
                }
                devices.append(Device(id: entry.id, name: name, osVersion: parsed.version ?? "?",
                                      model: entry.model, status: .connected, platform: .android,
                                      isEmulator: entry.isEmulator, sdkLevel: parsed.sdk ?? 0))
            } else {
                devices.append(entry)
            }
        }
        return devices
    }

    static let infoCommand = "getprop ro.build.version.release; getprop ro.build.version.sdk; settings get global device_name"

    /// Parses `adb devices -l`, e.g.
    /// `R5CT1234ABC  device usb:1-1 product:a54xeea model:SM_A546E device:a54x transport_id:2`.
    static func parseDeviceList(_ text: String) -> [Device] {
        text.split(separator: "\n").compactMap { rawLine -> Device? in
            let fields = rawLine.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 2, !rawLine.hasPrefix("List of devices"), !rawLine.hasPrefix("*") else { return nil }
            let serial = fields[0]
            // "no permissions" is two words; anything after the state is key:value pairs.
            let state = fields[1] == "no" ? "no permissions" : fields[1]
            var properties: [String: String] = [:]
            for field in fields.dropFirst(2) {
                let parts = field.split(separator: ":", maxSplits: 1).map(String.init)
                if parts.count == 2 { properties[parts[0]] = parts[1] }
            }
            let status: Device.Status = switch state {
            case "device": .connected
            case "unauthorized": .unauthorized
            default: .unavailable
            }
            let model = (properties["model"] ?? "").replacingOccurrences(of: "_", with: " ")
            return Device(id: serial, name: model.isEmpty ? serial : model, osVersion: "?", model: model,
                          status: status, platform: .android, isEmulator: serial.hasPrefix("emulator-"))
        }
    }

    /// Parses the three lines `infoCommand` prints: release, API level, user-set device name.
    static func parseInfo(_ text: String) -> (version: String?, sdk: Int?, name: String?) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        func line(_ index: Int) -> String? {
            guard lines.indices.contains(index), !lines[index].isEmpty, lines[index] != "null" else { return nil }
            return lines[index]
        }
        return (line(0), line(1).flatMap(Int.init), line(2))
    }

    // MARK: Commands (built as shell strings so they can be unit tested)

    static func screenshot(_ adb: URL, serial: String) async throws -> Data {
        // exec-out, not shell: shell would turn the PNG's \n bytes into \r\n on old devices.
        let output = try await ProcessRunner.check(adb, ["-s", serial, "exec-out", "screencap", "-p"])
        guard output.stdout.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            throw CommandError(message: ProcessRunner.lastLine(of: output.text) ?? "screencap returned no PNG")
        }
        return output.stdout
    }

    static func openURLCommand(_ url: String, package: String?) -> String {
        var command = "am start -a android.intent.action.VIEW -d \(quote(url))"
        if let package { command += " -p \(quote(package))" }
        return command
    }

    /// Some phones (OPPO, Xiaomi…) refuse the app-op grant; `&&` stops there instead of running
    /// provider commands that can only fail.
    static func setLocationCommand(latitude: Double, longitude: Double) -> String {
        var steps: [String] = []
        for provider in mockProviders {
            // add-test-provider fails when the provider is already a test provider; that is fine.
            steps.append("cmd location providers add-test-provider \(provider) >/dev/null 2>&1")
            steps.append("cmd location providers set-test-provider-enabled \(provider) true")
            steps.append("cmd location providers set-test-provider-location \(provider) --location \(latitude),\(longitude)")
        }
        return "appops set \(shellUID) android:mock_location allow && { \(steps.joined(separator: "; ")); }"
    }

    /// Never fails: on a phone that refused the grant there is nothing to undo.
    static func clearLocationCommand() -> String {
        let steps = mockProviders.map { "cmd location providers remove-test-provider \($0)" }
            + ["appops set \(shellUID) android:mock_location default"]
        return steps.map { "\($0) >/dev/null 2>&1" }.joined(separator: "; ") + "; true"
    }

    /// True when the phone's ROM stops adb from granting app ops (MANAGE_APP_OPS_MODES denied).
    static func isAppOpsBlocked(_ message: String) -> Bool {
        message.contains("MANAGE_APP_OPS_MODES")
    }

    /// `input text` cannot type spaces, so the text is split and spaces, tabs and new lines are
    /// sent as key events. Returns nil when the text holds a character `input text` cannot type.
    static func typeTextCommand(_ rawText: String) -> String? {
        let text = rawText.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        guard text.unicodeScalars.allSatisfy({ $0.isASCII && ($0.value >= 0x20 || "\n\t".unicodeScalars.contains($0)) }) else {
            return nil
        }
        var steps: [String] = []
        var chunk = ""
        func flush() {
            if !chunk.isEmpty { steps.append("input text \(quote(chunk))") }
            chunk = ""
        }
        for character in text {
            switch character {
            case " ": flush(); steps.append("input keyevent 62")
            case "\t": flush(); steps.append("input keyevent 61")
            case "\n": flush(); steps.append("input keyevent 66")
            default: chunk.append(character)
            }
        }
        flush()
        return steps.joined(separator: "; ")
    }

    /// Single-quotes a value for the phone's `sh` (adb shell joins its arguments into one command line).
    static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
