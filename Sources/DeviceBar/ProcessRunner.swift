import Foundation

/// Runs one child process and collects its output; shared by `DeviceCtl` (iPhone) and `Adb` (Android).
enum ProcessRunner {
    struct Output: Sendable {
        let status: Int32
        let stdout: Data
        let stderr: String

        var text: String { String(decoding: stdout, as: UTF8.self) + stderr }
    }

    static func run(_ executable: URL, _ arguments: [String], stdin: Data? = nil,
                    environment: [String: String]? = nil) async throws -> Output {
        let workDir = FileManager.default.temporaryDirectory.appending(path: "DeviceBar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        // Files, not pipes: a screenshot is several MB and would fill a pipe buffer.
        let outURL = workDir.appending(path: "out")
        let errURL = workDir.appending(path: "err")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        FileManager.default.createFile(atPath: errURL.path, contents: nil)

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        process.standardOutput = try FileHandle(forWritingTo: outURL)
        process.standardError = try FileHandle(forWritingTo: errURL)
        if let stdin {
            let inURL = workDir.appending(path: "in")
            try stdin.write(to: inURL)
            process.standardInput = try FileHandle(forReadingFrom: inURL)
        } else {
            process.standardInput = FileHandle.nullDevice
        }

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }

        let stdout = (try? Data(contentsOf: outURL)) ?? Data()
        let stderr = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
        return Output(status: status, stdout: stdout, stderr: stderr)
    }

    /// Runs a command and throws its last error line when it exits non-zero.
    @discardableResult
    static func check(_ executable: URL, _ arguments: [String], stdin: Data? = nil,
                      environment: [String: String]? = nil) async throws -> Output {
        let output = try await run(executable, arguments, stdin: stdin, environment: environment)
        guard output.status == 0 else {
            let text = output.stderr.isEmpty ? String(decoding: output.stdout, as: UTF8.self) : output.stderr
            throw CommandError(message: lastLine(of: text) ?? "\(executable.lastPathComponent) exit \(output.status)")
        }
        return output
    }

    static func lastLine(of text: String) -> String? {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty }
    }
}
