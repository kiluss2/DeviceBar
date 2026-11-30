import AppKit

/// Menu bar glyphs, drawn as template images so macOS tints them for light and dark menu bars.
/// Every frame keeps the phone outline; the animation plays on its screen. Frames are drawn once
/// and cached, so animating only swaps images.
enum MenuBarIcon {
    static let idle = draw("DeviceBar") { drawIdleScreen() }

    private static let busyFrames: [IconActivity: [NSImage]] = Dictionary(
        uniqueKeysWithValues: IconActivity.allCases.map { activity in
            (activity, loop(MenuBarIconState.loopFrames) { t in drawActivity(activity, t) })
        }
    )

    private static let successFrames: [NSImage] = (0...MenuBarIconState.successDrawFrames).map { frame in
        let progress = Double(frame) / Double(MenuBarIconState.successDrawFrames)
        return draw("DeviceBar, done") { drawTick(progress: progress) }
    }

    private static let failureFrames: [NSImage] = (0...MenuBarIconState.failureDrawFrames).map { frame in
        let progress = Double(frame) / Double(MenuBarIconState.failureDrawFrames)
        return draw("DeviceBar, failed", shake: shakeOffset(progress)) { drawCross(progress: progress) }
    }

    /// The image for a state at a frame. With Reduce Motion on, busy states hold one still frame
    /// and finished states appear already drawn.
    static func image(for state: MenuBarIconState, frame: Int, reduceMotion: Bool = false) -> NSImage {
        switch state {
        case .idle:
            return idle
        case .busy(let activity):
            let frames = busyFrames[activity] ?? []
            guard !frames.isEmpty else { return idle }
            return frames[reduceMotion ? frames.count / 2 : frame % frames.count]
        case .success:
            return successFrames[reduceMotion ? successFrames.count - 1 : min(frame, successFrames.count - 1)]
        case .failure:
            return failureFrames[reduceMotion ? failureFrames.count - 1 : min(frame, failureFrames.count - 1)]
        }
    }

    // MARK: Canvas

    private static let size = NSSize(width: 18, height: 18)
    /// Tall phone using nearly the full menu bar height.
    private static let phoneRect = NSRect(x: 3.5, y: 0.75, width: 11, height: 16.5)
    /// The area inside the outline where animations play.
    private static let screenRect = NSRect(x: 5.25, y: 2.5, width: 7.5, height: 13)
    private static let center = NSPoint(x: 9, y: 9)

    private static func loop(_ count: Int, _ body: @escaping (Double) -> Void) -> [NSImage] {
        (0..<count).map { frame in
            draw("DeviceBar, working") { body(Double(frame) / Double(count)) }
        }
    }

    private static func draw(_ description: String, shake: CGFloat = 0, _ body: @escaping () -> Void) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            let transform = NSAffineTransform()
            transform.translateX(by: shake, yBy: 0)
            transform.concat()
            ink().set()
            let phone = NSBezierPath(roundedRect: phoneRect, xRadius: 3, yRadius: 3)
            phone.lineWidth = 1.5
            phone.stroke()
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: screenRect, xRadius: 1.6, yRadius: 1.6).addClip()
            body()
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    /// Template images only use alpha, so fades are drawn with a translucent black.
    private static func ink(_ alpha: CGFloat = 1) -> NSColor {
        NSColor.black.withAlphaComponent(alpha)
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat = 1.3, alpha: CGFloat = 1) {
        ink(alpha).setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    // MARK: Screens

    /// Small connection arcs.
    private static func drawIdleScreen() {
        let c = NSPoint(x: 9, y: 6.2)
        ink().setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 1, y: c.y - 1, width: 2, height: 2)).fill()
        for radius in [2.6, 4.4] {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: c, radius: radius, startAngle: 50, endAngle: 130)
            stroke(arc, width: 1.2)
        }
    }

    private static func drawActivity(_ activity: IconActivity, _ t: Double) {
        switch activity {
        case .capture: drawCapture(t)
        case .send: drawArrow(t, down: true)
        case .receive: drawArrow(t, down: false)
        case .location: drawPin(t)
        case .working: drawSpinner(t)
        }
    }

    /// A lens whose iris opens and closes, with a flash at the start of each loop.
    private static func drawCapture(_ t: Double) {
        if t < 0.25 {
            ink(0.85 * (1 - t / 0.25)).setFill()
            screenRect.fill()
        }
        stroke(NSBezierPath(ovalIn: NSRect(x: center.x - 2.7, y: center.y - 2.7, width: 5.4, height: 5.4)))
        let iris = 0.7 + 0.9 * (0.5 - 0.5 * cos(t * 2 * .pi))
        ink().setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - iris, y: center.y - iris, width: iris * 2, height: iris * 2)).fill()
    }

    /// An arrow sliding through the screen (down = into the phone, up = out of it), with a
    /// second one half a loop behind so the motion reads as continuous.
    private static func drawArrow(_ t: Double, down: Bool) {
        for phase in [t, (t + 0.5).truncatingRemainder(dividingBy: 1)] {
            let travel = screenRect.height + 6
            let tipY = down ? screenRect.maxY + 1 - phase * travel : screenRect.minY - 1 + phase * travel
            let tail = down ? tipY + 4 : tipY - 4
            let head: CGFloat = down ? 2 : -2
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: center.x, y: tail))
            arrow.line(to: NSPoint(x: center.x, y: tipY))
            arrow.move(to: NSPoint(x: center.x - 2, y: tipY + head))
            arrow.line(to: NSPoint(x: center.x, y: tipY))
            arrow.line(to: NSPoint(x: center.x + 2, y: tipY + head))
            stroke(arrow, width: 1.4)
        }
    }

    /// A map pin that hops once per loop, with a ring spreading from where it lands.
    private static func drawPin(_ t: Double) {
        let hop = 2.4 * sin(t * .pi)
        let ground: CGFloat = 4.6
        let ring = t
        stroke(NSBezierPath(ovalIn: NSRect(x: center.x - 1 - ring * 2.6, y: ground - 0.5 - ring * 0.6,
                                           width: 2 + ring * 5.2, height: 1 + ring * 1.2)),
               width: 1, alpha: 1 - ring)
        let headCenter = NSPoint(x: center.x, y: ground + 4.6 + hop)
        let pin = NSBezierPath()
        pin.move(to: NSPoint(x: center.x, y: ground + 0.6 + hop))
        pin.appendArc(withCenter: headCenter, radius: 2.2, startAngle: 235, endAngle: -55, clockwise: true)
        pin.close()
        stroke(pin, width: 1.2)
        ink().setFill()
        NSBezierPath(ovalIn: NSRect(x: headCenter.x - 0.75, y: headCenter.y - 0.75, width: 1.5, height: 1.5)).fill()
    }

    /// A three-quarter ring turning clockwise.
    private static func drawSpinner(_ t: Double) {
        let start = 90 - t * 360
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: 2.8, startAngle: start, endAngle: start - 270, clockwise: true)
        stroke(arc, width: 1.5)
    }

    /// A tick drawn left to right; `progress` 0…1.
    private static func drawTick(progress: Double) {
        let points = [NSPoint(x: 6.3, y: 9.2), NSPoint(x: 8.2, y: 7.2), NSPoint(x: 11.8, y: 11.4)]
        stroke(partialPath(points, progress: progress), width: 1.6)
    }

    /// A cross drawn stroke by stroke; `progress` 0…1.
    private static func drawCross(progress: Double) {
        let first = min(1, progress * 2)
        let second = max(0, progress * 2 - 1)
        let path = partialPath([NSPoint(x: 6.6, y: 11.4), NSPoint(x: 11.4, y: 6.6)], progress: first)
        if second > 0 {
            path.append(partialPath([NSPoint(x: 11.4, y: 11.4), NSPoint(x: 6.6, y: 6.6)], progress: second))
        }
        stroke(path, width: 1.6)
    }

    /// A quick side-to-side shake while the cross is drawn.
    private static func shakeOffset(_ progress: Double) -> CGFloat {
        CGFloat(sin(progress * 3 * 2 * .pi) * 1.2 * (1 - progress))
    }

    /// The polyline through `points`, cut at `progress` of its length.
    private static func partialPath(_ points: [NSPoint], progress: Double) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = points.first, progress > 0 else { return path }
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var remaining = lengths.reduce(0, +) * min(1, progress)
        path.move(to: first)
        for (index, length) in lengths.enumerated() where remaining > 0 {
            let from = points[index]
            let to = points[index + 1]
            let fraction = min(1, remaining / length)
            path.line(to: NSPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction))
            remaining -= length
        }
        return path
    }
}
