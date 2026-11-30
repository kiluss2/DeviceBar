/// The menu bar icon's state: idle, animating a running command, or showing how it ended.
enum MenuBarIconState: Equatable, Sendable {
    case idle
    case busy(IconActivity)
    case success
    case failure

    /// Frames per second for every animation; low enough to cost nothing in the menu bar.
    static let framesPerSecond = 12
    /// Frames a busy animation takes before it repeats (one second).
    static let loopFrames = 12
    /// Frames the tick takes to draw, and how long the finished state stays before going idle.
    static let successDrawFrames = 5
    static let successFrames = 14
    static let failureDrawFrames = 6
    static let failureFrames = 20

    /// How many frames a finished state shows before the icon goes back to idle; nil while it loops.
    var endFrame: Int? {
        switch self {
        case .idle, .busy: nil
        case .success: Self.successFrames
        case .failure: Self.failureFrames
        }
    }
}
