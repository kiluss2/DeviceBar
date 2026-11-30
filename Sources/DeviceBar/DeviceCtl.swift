import Foundation

/// Thin async wrapper over `xcrun devicectl` (iPhone); every call runs one child process.
enum DeviceCtl {
    private static let xcrun = URL(filePath: "/usr/bin/xcrun")

    @discardableResult
    static func check(_ arguments: [String], stdin: Data? = nil) async throws -> ProcessRunner.Output {
        try await ProcessRunner.check(xcrun, ["devicectl"] + arguments, stdin: stdin)
    }

    static func listDevices() async throws -> [Device] {
        let output = try await check(["list", "devices", "--quiet", "--json-output", "-"])
        guard
            let root = try JSONSerialization.jsonObject(with: output.stdout) as? [String: Any],
            let result = root["result"] as? [String: Any],
            let entries = result["devices"] as? [[String: Any]]
        else {
            throw CommandError(message: "Could not read the device list")
        }

        return entries.compactMap { entry -> Device? in
            let hardware = entry["hardwareProperties"] as? [String: Any] ?? [:]
            let properties = entry["deviceProperties"] as? [String: Any] ?? [:]
            let connection = entry["connectionProperties"] as? [String: Any] ?? [:]
            guard hardware["reality"] as? String != "simulated" else { return nil }

            let id = hardware["udid"] as? String ?? entry["identifier"] as? String ?? ""
            guard !id.isEmpty else { return nil }

            let status: Device.Status = switch connection["tunnelState"] as? String {
            case "connected": .connected
            case "unavailable": .unavailable
            default: properties["bootState"] as? String == "booted" ? .available : .unavailable
            }

            return Device(
                id: id,
                name: properties["name"] as? String ?? id,
                osVersion: properties["osVersionNumber"] as? String ?? "?",
                model: hardware["marketingName"] as? String ?? "",
                status: status
            )
        }
    }
}
