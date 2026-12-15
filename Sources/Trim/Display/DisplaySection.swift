import SwiftUI

struct DisplaySection: View {
    let displays: [Display]
    let setBrightness: (CGDirectDisplayID, Double) -> Void

    var body: some View {
        if !displays.isEmpty {
            Card {
                ForEach(displays) { display in
                    HStack(spacing: 8) {
                        Image(systemName: display.control == .builtIn ? "laptopcomputer" : "display")
                            .font(.trimSymbol)
                            .foregroundStyle(display.control == .gamma ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                            .frame(width: 20)
                        LevelSlider(value: display.brightness, symbol: "sun.max.fill") { setBrightness(display.id, $0) }
                    }
                    .help(display.control == .gamma ? display.name + "，软件调光" : display.name)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(display.name + "亮度")
                }
            }
        }
    }
}
