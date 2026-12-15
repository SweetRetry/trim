import AppKit

/// Battery ring around a Wi‑Fi fan, drawn in a 20 × 20 unit space (y up).
enum Glyph {
    static func image(_ status: Status, awake: Bool = false, size: CGFloat = 19) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            draw(status, awake: awake, foreground: dark ? .white : .black, scale: size / 20)
            return true
        }
        image.accessibilityDescription = accessibilityLabel(status, awake: awake)
        return image
    }

    static func menuBarImage(_ status: Status, throughput: Throughput?, awake: Bool = false, size: CGFloat = 19) -> NSImage {
        guard let throughput else { return image(status, awake: awake, size: size) }
        let lines = [Throughput.label(throughput.up) + "↑", Throughput.label(throughput.down) + "↓"]
        let font = NSFont.monospacedDigitSystemFont(ofSize: size * 0.47, weight: .medium)
        let columnWidth = ["888K/s↑", "888M/s↑"].map { NSAttributedString(string: $0, attributes: [.font: font]).size().width }.max()!.rounded(.up)
        let gap = size * 0.3
        let image = NSImage(size: NSSize(width: size + gap + columnWidth, height: size), flipped: false) { _ in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let fg: NSColor = dark ? .white : .black
            draw(status, awake: awake, foreground: fg, scale: size / 20)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .right
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg, .paragraphStyle: paragraph]
            let lineHeight = size / 2
            for (row, line) in lines.enumerated() {
                let box = NSRect(x: size + gap, y: size - lineHeight * CGFloat(row + 1) - 0.5, width: columnWidth, height: lineHeight + 1)
                NSAttributedString(string: line, attributes: attributes).draw(with: box, options: .usesLineFragmentOrigin)
            }
            return true
        }
        image.accessibilityDescription = accessibilityLabel(status, awake: awake) + "，下行 " + lines[1].dropLast() + "，上行 " + lines[0].dropLast()
        return image
    }

    private static func accessibilityLabel(_ status: Status, awake: Bool) -> String {
        status.accessibilityLabel + (awake ? "，保持唤醒中" : "")
    }

    static func draw(_ status: Status, awake: Bool = false, foreground fg: NSColor, scale: CGFloat) {
        let dim = fg.withAlphaComponent(0.3)
        let badges = [status.power?.onAdapter == true ? Badge.bolt : nil, awake ? Badge.awake : nil].compactMap { $0 }

        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.scale(by: scale)
        transform.concat()
        if !badges.isEmpty { cutout(badges).addClip() }
        if let power = status.power { ring(power, fg: fg, dim: dim) }
        fan(status.wifi, fg: fg, dim: dim)
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        transform.concat()
        fg.setFill()
        badges.forEach { $0.shape.fill() }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static let center = NSPoint(x: 10, y: 10)
    private static let ringRadius: CGFloat = 8.4
    private static let ringWidth: CGFloat = 1.6
    private static let fanBase = NSPoint(x: 10, y: 6.8)
    private static let fanRadii: [CGFloat] = [2.5, 4.3, 6.1]
    private static let fanWidth: CGFloat = 1.35

    private static func ring(_ power: Power, fg: NSColor, dim: NSColor) {
        let track = NSBezierPath(ovalIn: NSRect(x: center.x - ringRadius, y: center.y - ringRadius,
                                                width: ringRadius * 2, height: ringRadius * 2))
        track.lineWidth = ringWidth
        dim.setStroke()
        track.stroke()

        let fraction = max(CGFloat(power.level), 0.5) / 100
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: ringRadius, startAngle: 90,
                      endAngle: 90 - 360 * fraction, clockwise: true)
        arc.lineWidth = ringWidth
        arc.lineCapStyle = .round
        switch power.tone {
        case .normal: fg.setStroke()
        case .critical: NSColor.systemRed.setStroke()
        case .saving: NSColor.systemYellow.setStroke()
        }
        arc.stroke()
    }

    private static func fan(_ wifi: WiFi, fg: NSColor, dim: NSColor) {
        let off = wifi == .off
        let lit = wifi.bars

        (lit > 0 ? fg : dim).setFill()
        NSBezierPath(ovalIn: NSRect(x: fanBase.x - 1.05, y: fanBase.y - 1.05, width: 2.1, height: 2.1)).fill()

        for (index, radius) in fanRadii.enumerated() {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: fanBase, radius: radius, startAngle: 135, endAngle: 45, clockwise: true)
            arc.lineWidth = fanWidth
            arc.lineCapStyle = .round
            (index < lit ? fg : dim).setStroke()
            arc.stroke()
        }

        if off {
            let slash = NSBezierPath()
            slash.move(to: NSPoint(x: 5.8, y: 13.2))
            slash.line(to: NSPoint(x: 14.2, y: 6.2))
            slash.lineWidth = fanWidth
            slash.lineCapStyle = .round
            fg.setStroke()
            slash.stroke()
        }
    }

    private static func cutout(_ badges: [Badge]) -> NSBezierPath {
        let path = NSBezierPath(rect: NSRect(x: -2, y: -2, width: 24, height: 24))
        badges.forEach { path.appendOval(in: $0.clearance) }
        path.windingRule = .evenOdd
        return path
    }

    private enum Badge {
        case bolt
        case awake

        var clearance: NSRect {
            switch self {
            case .bolt: NSRect(x: 16.6 - 4.3, y: 3.4 - 4.3, width: 8.6, height: 8.6)
            case .awake: NSRect(x: 16.6 - 3.7, y: 16.6 - 3.7, width: 7.4, height: 7.4)
            }
        }

        var shape: NSBezierPath {
            switch self {
            case .bolt: Glyph.bolt
            case .awake: NSBezierPath(ovalIn: NSRect(x: 16.6 - 2.2, y: 16.6 - 2.2, width: 4.4, height: 4.4))
            }
        }
    }

    private static var bolt: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 17.3, y: 6.6))
        path.line(to: NSPoint(x: 14.9, y: 3.0))
        path.line(to: NSPoint(x: 16.5, y: 3.0))
        path.line(to: NSPoint(x: 16.0, y: 0.2))
        path.line(to: NSPoint(x: 18.4, y: 3.8))
        path.line(to: NSPoint(x: 16.8, y: 3.8))
        path.close()
        return path
    }
}
