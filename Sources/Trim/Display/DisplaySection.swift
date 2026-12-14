import SwiftUI

struct DisplaySection: View {
    let displays: [ExternalDisplay]
    let setBrightness: (CGDirectDisplayID, Double) -> Void

    var body: some View {
        if !displays.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 16) {
                ForEach(displays) { display in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "display").frame(width: 20)
                            Text(display.name).font(.headline)
                            Spacer()
                            if display.control == .gamma {
                                Text("软件调光").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        LevelSlider(value: display.brightness, symbol: "sun.max.fill") { setBrightness(display.id, $0) }
                    }
                }
                }
            }
        }
    }
}
