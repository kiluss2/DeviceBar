import Foundation
import Testing
@testable import DeviceBar

struct HomebrewTests {
    @Test func locatesBrew() {
        #expect(Homebrew.locate { $0 == "/usr/local/bin/brew" }?.path == "/usr/local/bin/brew")
        #expect(Homebrew.locate { _ in true }?.path == "/opt/homebrew/bin/brew")
        #expect(Homebrew.locate { _ in false } == nil)
    }

    @Test func givesBrewItsOwnPath() {
        let environment = Homebrew.environment(for: URL(filePath: "/opt/homebrew/bin/brew"), base: ["PATH": "/usr/bin:/bin", "HOME": "/Users/test"])
        #expect(environment["PATH"] == "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(environment["HOME"] == "/Users/test")
    }

    /// A shell script stands in for brew; nothing is installed.
    @Test func runsTheCaskInstall() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "DeviceBarTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let brew = dir.appending(path: "brew")
        try "#!/bin/sh\necho \"$* | $PATH\" > \"\(dir.path)/calls\"\n".write(to: brew, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: brew.path)

        try await Homebrew.installPlatformTools(brew)
        let call = try String(contentsOf: dir.appending(path: "calls"), encoding: .utf8)
        #expect(call == "install --cask android-platform-tools | \(dir.path):/usr/bin:/bin:/usr/sbin:/sbin\n")

        try "#!/bin/sh\necho 'Error: Download failed' >&2\nexit 1\n".write(to: brew, atomically: true, encoding: .utf8)
        await #expect(throws: CommandError.self) { try await Homebrew.installPlatformTools(brew) }
    }
}
