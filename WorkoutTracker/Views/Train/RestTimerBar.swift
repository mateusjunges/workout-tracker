import SwiftUI

struct RestTimerBar: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let remaining = max(timer.endDate?.timeIntervalSince(context.date) ?? 0, 0)
            let progress = timer.total > 0 ? remaining / timer.total : 0

            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Theme.raised, lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Rest")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        // Sized like the countdown below it, so "Descanso" never breaks mid word.
                        .lineLimit(1)
                        .fixedSize()
                    Text(Duration.seconds(remaining.rounded(.up)).formatted(.time(pattern: .minuteSecond).locale(.app)))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        // Never wraps, even on a narrow display such as the outer one of iPhone Duo.
                        .lineLimit(1)
                        .fixedSize()
                }

                Spacer()

                pill(Text(verbatim: "−15")) { timer.add(-15) }
                    .accessibilityLabel("15 seconds less")
                pill(Text(verbatim: "+15")) { timer.add(15) }
                    .accessibilityLabel("15 seconds more")
                pill(Text("Skip", comment: "Skip the rest"), highlighted: true) { timer.skip() }
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().stroke(Theme.separator, lineWidth: 1))
        }
    }

    private func pill(_ title: Text, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(highlighted ? Color.black : Color.white)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(highlighted ? Theme.accent : Theme.raised, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
