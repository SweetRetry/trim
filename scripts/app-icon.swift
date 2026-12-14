// Usage: swift scripts/app-icon.swift Resources/AppIcon.icns
import AppKit
import SwiftUI

let ink = Color(red: 0.11, green: 0.11, blue: 0.12)
let stroke: CGFloat = 64
let bars: [CGFloat] = [200, 380, 290, 190, 120]
let step: CGFloat = 104
let tail: CGFloat = step * 0.6

struct AppIcon: View {
    private let shape = RoundedRectangle(cornerRadius: 185, style: .continuous)

    var body: some View {
        ZStack {
            shape
                .fill(.white)
                .overlay(shape.strokeBorder(.black.opacity(0.08), lineWidth: 2))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.14), radius: 10, y: 6)
            Canvas { context, _ in
                let style = StrokeStyle(lineWidth: stroke, lineCap: .round)
                var x = 512 - (step * CGFloat(bars.count) + tail) / 2
                for height in bars {
                    var bar = Path()
                    bar.move(to: CGPoint(x: x, y: 512 - (height - stroke) / 2))
                    bar.addLine(to: CGPoint(x: x, y: 512 + (height - stroke) / 2))
                    context.stroke(bar, with: .color(ink), style: style)
                    x += step
                }
                var calm = Path()
                calm.move(to: CGPoint(x: x, y: 512))
                calm.addLine(to: CGPoint(x: x + tail, y: 512))
                context.stroke(calm, with: .color(ink), style: style)
            }
        }
        .frame(width: 1024, height: 1024)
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
