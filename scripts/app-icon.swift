// Usage: swift scripts/app-icon.swift Resources/AppIcon.icns
import AppKit
import SwiftUI

let mint = Color(red: 0.36, green: 0.92, blue: 0.70)
let sky = Color(red: 0.35, green: 0.70, blue: 1.0)
let navy = Color(red: 0.10, green: 0.13, blue: 0.22)
let level = 0.7

struct AppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.22, green: 0.27, blue: 0.40), Color(red: 0.06, green: 0.08, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 3))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 10)
            Canvas { context, _ in
                drawScale(context)
                drawKnob(context)
            }
        }
        .frame(width: 1024, height: 1024)
    }

    private func point(_ angle: Double, _ radius: CGFloat) -> CGPoint {
        CGPoint(x: 512 + radius * cos(angle), y: 512 + radius * sin(angle))
    }

    private func drawScale(_ context: GraphicsContext) {
        let ticks = 20
        for index in 0...ticks {
            let t = Double(index) / Double(ticks)
            let angle = (135 + 270 * t) * .pi / 180
            var tick = Path()
            tick.move(to: point(angle, 286))
            tick.addLine(to: point(angle, 336))
            let lit = Color(red: 0.35 + 0.01 * t, green: 0.70 + 0.22 * t, blue: 1.0 - 0.30 * t)
            context.stroke(tick, with: .color(t <= level ? lit : .white.opacity(0.18)), style: StrokeStyle(lineWidth: 22, lineCap: .round))
        }
    }

    private func drawKnob(_ context: GraphicsContext) {
        let radius: CGFloat = 206
        let disc = Path(ellipseIn: CGRect(x: 512 - radius, y: 512 - radius, width: radius * 2, height: radius * 2))
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.5), radius: 26, y: 18))
            layer.fill(disc, with: .linearGradient(Gradient(colors: [Color(white: 0.97), Color(white: 0.74)]), startPoint: CGPoint(x: 512, y: 512 - radius), endPoint: CGPoint(x: 512, y: 512 + radius)))
        }
        let bevel = Path(ellipseIn: CGRect(x: 512 - radius + 10, y: 512 - radius + 10, width: (radius - 10) * 2, height: (radius - 10) * 2))
        context.stroke(bevel, with: .linearGradient(Gradient(colors: [.white.opacity(0.9), .black.opacity(0.10)]), startPoint: CGPoint(x: 512, y: 512 - radius), endPoint: CGPoint(x: 512, y: 512 + radius)), lineWidth: 5)
        let angle = (135 + 270 * level) * .pi / 180
        var indicator = Path()
        indicator.move(to: point(angle, 96))
        indicator.addLine(to: point(angle, 168))
        context.stroke(indicator, with: .color(navy), style: StrokeStyle(lineWidth: 36, lineCap: .round))
    }
}

@MainActor func png(pixels: Int) -> Data {
    let renderer = ImageRenderer(content: AppIcon())
    renderer.scale = CGFloat(pixels) / 1024
    guard let image = renderer.cgImage else { fatalError("render failed at \(pixels)px") }
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
MainActor.assumeIsolated {
    for points in [16, 32, 128, 256, 512] {
        try! png(pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
        try! png(pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try! iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
