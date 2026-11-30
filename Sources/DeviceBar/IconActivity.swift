/// What the menu bar icon animates while a command runs. Commands that move data the same way
/// share one animation, so the icon tells you the direction rather than the exact command.
enum IconActivity: CaseIterable, Sendable {
    /// Screenshot: a lens with a flash.
    case capture
    /// Mac → device (send clipboard, open link, type text): an arrow sliding down into the phone.
    case send
    /// Device → Mac (get clipboard): an arrow sliding up out of the phone.
    case receive
    /// Simulate or clear location: a bouncing pin.
    case location
    /// Refresh devices, install adb: a spinner.
    case working
}
