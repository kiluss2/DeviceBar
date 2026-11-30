import Foundation

/// Installs Android platform-tools (adb) with Homebrew when adb is missing.
enum Homebrew {
    static let platformToolsCask = "android-platform-tools"
    /// Where to send people who have no Homebrew.
    static let platformToolsPage = URL(string: "https://developer.android.com/tools/releases/platform-tools")!

    static func locate(isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> URL? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first(where: isExecutable).map { URL(filePath: $0) }
    }

    /// A Mac app started from Finder gets a bare PATH; brew needs its own bin folder and the system tools.
    static func environment(for brew: URL, base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var environment = base
        let brewBin = brew.deletingLastPathComponent().path
        environment["PATH"] = "\(brewBin):/usr/bin:/bin:/usr/sbin:/sbin"
        environment["HOMEBREW_NO_ENV_HINTS"] = "1"
        return environment
    }

    static func installPlatformTools(_ brew: URL) async throws {
        try await ProcessRunner.check(brew, ["install", "--cask", platformToolsCask], environment: environment(for: brew))
    }
}
