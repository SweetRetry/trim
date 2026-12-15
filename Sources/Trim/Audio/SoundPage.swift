import SwiftUI

struct SoundPage: View {
    let output: OutputState
    let input: InputState
    let selectOutput: (OutputDevice) -> Void
    let setCap: (Float?) -> Void
    let selectInput: (InputDevice) -> Void
    let back: () -> Void

    private static let capChoices: [Float?] = [nil, 0.5, 0.6, 0.7, 0.8, 0.9]

    var body: some View {
        VStack(spacing: 6) {
            PageHeader(title: "声音", back: back)
            Card {
                Text("输出").font(.trimDetail).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(output.devices) { device in
                        ChoiceRow(symbol: device.symbol, title: device.name, detail: capDetail(device), isSelected: device.id == output.currentID) {
                            selectOutput(device)
                        }
                    }
                }
                if output.current?.volume != nil { capPicker }
            }
            Card {
                Text("输入").font(.trimDetail).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(input.devices) { device in
                        ChoiceRow(symbol: device.isMuted == true ? "mic.slash.fill" : "mic.fill", title: device.name,
                                  detail: device.isMuted == true ? "已静音" : nil, isSelected: device.id == input.currentID) {
                            selectInput(device)
                        }
                    }
                }
            }
            HStack {
                FooterButton(title: "声音设置…") { SystemSettings.open("com.apple.Sound-Settings.extension") }
                Spacer()
            }
            .padding(.horizontal, 8)
        }
    }

    private func capDetail(_ device: OutputDevice) -> String? {
        guard device.volume != nil else { return nil }
        return output.caps[device.uid].map { "上限 \(Int(($0 * 100).rounded()))%" } ?? "无上限"
    }

    private var capPicker: some View {
        HStack(spacing: 4) {
            Text("最大音量").font(.trimDetail).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            ForEach(Self.capChoices, id: \.self) { cap in
                ChipButton(title: cap.map { "\(Int(($0 * 100).rounded()))" } ?? "不限", isOn: output.currentCap == cap) { setCap(cap) }
            }
        }
        .padding(.top, 2)
    }
}
