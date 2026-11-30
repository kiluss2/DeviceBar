import AppKit
import Testing
@testable import DeviceBar

@MainActor
struct MenuBarIconTests {
    @Test func everyStateHasFramesOfMenuBarSize() {
        var states: [MenuBarIconState] = [.idle, .success, .failure]
        states += IconActivity.allCases.map { .busy($0) }
        for state in states {
            for frame in 0..<30 {
                let image = MenuBarIcon.image(for: state, frame: frame)
                #expect(image.size == NSSize(width: 18, height: 18))
                #expect(image.isTemplate)
            }
        }
    }

    @Test func busyLoopsAndFinishedStatesHoldTheirLastFrame() {
        let loop = MenuBarIconState.loopFrames
        #expect(MenuBarIcon.image(for: .busy(.send), frame: 3) === MenuBarIcon.image(for: .busy(.send), frame: 3 + loop))
        #expect(MenuBarIcon.image(for: .success, frame: 50) === MenuBarIcon.image(for: .success, frame: MenuBarIconState.successDrawFrames))
        #expect(MenuBarIcon.image(for: .failure, frame: 0, reduceMotion: true)
            === MenuBarIcon.image(for: .failure, frame: MenuBarIconState.failureDrawFrames))
        #expect(MenuBarIconState.success.endFrame == MenuBarIconState.successFrames)
        #expect(MenuBarIconState.busy(.capture).endFrame == nil)
    }

    /// Writes every frame into one PNG to eyeball: `DEVICEBAR_ICON_SHEET=/path/sheet.png swift test`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DEVICEBAR_ICON_SHEET"] != nil))
    func writesContactSheet() throws {
        let path = try #require(ProcessInfo.processInfo.environment["DEVICEBAR_ICON_SHEET"])
        let rows: [(MenuBarIconState, Int)] = IconActivity.allCases.map { (.busy($0), MenuBarIconState.loopFrames) }
            + [(.success, MenuBarIconState.successDrawFrames + 1), (.failure, MenuBarIconState.failureDrawFrames + 1), (.idle, 1)]
        let scale: CGFloat = 5, cell: CGFloat = 18 * scale + 10
        let sheet = NSImage(size: NSSize(width: cell * 12, height: cell * CGFloat(rows.count)), flipped: true) { rect in
            NSColor.white.setFill()
            rect.fill()
            for (row, (state, count)) in rows.enumerated() {
                for frame in 0..<count {
                    let image = MenuBarIcon.image(for: state, frame: frame)
                    image.draw(in: NSRect(x: CGFloat(frame) * cell + 5, y: CGFloat(row) * cell + 5, width: 18 * scale, height: 18 * scale),
                               from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            }
            return true
        }
        let tiff = try #require(sheet.tiffRepresentation)
        let png = try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
        try png.write(to: URL(filePath: path))
    }
}
