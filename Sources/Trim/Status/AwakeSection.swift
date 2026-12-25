import SwiftUI

struct AwakeRow: View {
    let state: AwakeState
    let setOn: (Bool) -> Void
    let open: () -> Void

    var body: some View {
        Card {
            HStack(spacing: 8) {
                IconToggle(symbol: "cup.and.heat.waves.fill", isOn: state.isOn) { setOn(!state.isOn) }
                    .help(state.isOn ? "结束保持唤醒" : "保持唤醒")
                    .accessibilityLabel("保持唤醒")
                    .accessibilityValue(state.isOn ? "开" : "关")
                NavigationRow(title: "保持唤醒", action: open) {
                    EmptyView()
                } trailing: {
                    EveryMinute(of: state) { Text(state.summary(at: $0)).font(.trimDetail).monospacedDigit().foregroundStyle(.secondary) }
                }
                .help("选择唤醒方式与时长")
            }
        }
    }
}

struct AwakePage: View {
    let state: AwakeState
    let setOn: (Bool) -> Void
    let setMode: (AwakeMode) -> Void
    let setDuration: (AwakeDuration) -> Void
    let back: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            PageHeader(title: "保持唤醒", back: back) {
                Toggle("保持唤醒", isOn: Binding(get: { state.isOn }, set: setOn))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            Card {
                VStack(spacing: 0) {
                    ForEach(AwakeMode.allCases, id: \.self) { mode in
                        ChoiceRow(symbol: mode.symbol, title: mode.title, detail: mode.detail, isSelected: state.mode == mode) { setMode(mode) }
                    }
                }
                HStack(spacing: 4) {
                    ForEach(AwakeDuration.allCases, id: \.self) { duration in
                        ChipButton(title: duration.label, isOn: state.duration == duration) { setDuration(duration) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            }
            EveryMinute(of: state) { Text(state.footnote(at: $0)) }
                .font(.trimDetail)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
        }
    }
}

private struct EveryMinute<Content: View>: View {
    let state: AwakeState
    @ViewBuilder let content: (Date) -> Content

    init(of state: AwakeState, @ViewBuilder content: @escaping (Date) -> Content) {
        self.state = state
        self.content = content
    }

    var body: some View {
        if case .until(let end) = state.activity {
            TimelineView(.periodic(from: end.addingTimeInterval(-86_400), by: 60)) { content($0.date) }
        } else {
            content(.now)
        }
    }
}
