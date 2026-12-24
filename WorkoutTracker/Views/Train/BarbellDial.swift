import SwiftUI

/// Scrub through the same loadable weights as the wheel. The needle stays
/// fixed while the tick marks track the finger, including between steps.
struct BarbellDial: View {
    let scale: WeightScale
    @Binding var selection: Int
    @Environment(AppSettings.self) private var settings
    @State private var dragStart: Int?
    @GestureState private var offset: CGFloat = 0
    private let spacing: CGFloat = 15

    var body: some View {
        GeometryReader { proxy in
            let center = proxy.size.width / 2
            let position = min(CGFloat(scale.count - 1), max(0, CGFloat(dragStart ?? selection) - offset / spacing))
            Canvas { context, size in
                let radius = size.width * 1.5
                let stride = max(4, Int(ceil(10 / scale.step)))
                let range = Int(ceil(center / spacing)) + 1
                let start = max(0, Int(position) - range)
                let end = min(scale.count - 1, Int(position) + range)
                for index in start...end {
                    let angle = (CGFloat(index) - position) * spacing / radius
                    let major = index.isMultiple(of: stride)
                    var tick = context
                    tick.translateBy(x: center, y: radius + 12)
                    tick.rotate(by: .radians(angle))
                    tick.translateBy(x: 0, y: -radius)
                    let height: CGFloat = major ? 26 : 15
                    let rect = CGRect(x: -1, y: 0, width: 2, height: height)
                    tick.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(.white.opacity(major ? 0.95 : 0.58)))
                    if major {
                        let value = settings.number(scale.value(at: index))
                        let text = Text(verbatim: value).font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                        tick.draw(text, at: CGPoint(x: 0, y: 42))
                    }
                }
                let needle = CGRect(x: center - 2, y: 0, width: 4, height: 44)
                context.fill(Path(roundedRect: needle, cornerRadius: 2), with: .color(Theme.accent))
            }
            .mask(LinearGradient(colors: [.clear, .black, .black, .black, .clear],
                                 startPoint: .leading, endPoint: .trailing))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($offset) { value, offset, _ in offset = value.translation.width }
                .onChanged { value in
                    if dragStart == nil { dragStart = selection }
                    select((dragStart ?? selection) - Int((value.translation.width / spacing).rounded()))
                }
                .onEnded { value in
                    if abs(value.translation.width) < 4 {
                        select((dragStart ?? selection) + Int(((value.location.x - center) / spacing).rounded()))
                    }
                    dragStart = nil
                })
            .onChange(of: offset) { _, new in
                if new == 0 { dragStart = nil }
            }
        }
        .frame(height: 88)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement()
        .accessibilityLabel("Adjust weight")
        .accessibilityValue(Text(verbatim: "\(settings.number(scale.value(at: selection))) \(settings.unit.rawValue)"))
        .accessibilityAdjustableAction { direction in
            select(selection + (direction == .increment ? 1 : -1))
        }
    }

    private func select(_ index: Int) {
        selection = min(max(index, 0), scale.count - 1)
    }
}

/// A five-by-seven LED display. Preserve the decimal separator of the app's locale.
struct DotWeight: View {
    let value: String

    private static let digits = [
        [14, 17, 17, 17, 17, 17, 14], [4, 12, 4, 4, 4, 4, 14],
        [14, 17, 1, 2, 4, 8, 31], [30, 1, 1, 14, 1, 1, 30],
        [2, 6, 10, 18, 31, 2, 2], [31, 16, 16, 30, 1, 1, 30],
        [14, 16, 16, 30, 17, 17, 14], [31, 1, 2, 4, 8, 8, 8],
        [14, 17, 17, 14, 17, 17, 14], [14, 17, 17, 15, 1, 1, 14]
    ]

    var body: some View {
        let columns = value.reduce(-1) { $0 + ($1.isNumber ? 6 : 2) }
        Canvas { context, size in
            let pitch = size.width / CGFloat(columns)
            var x = pitch / 2
            for character in value {
                if let digit = character.wholeNumberValue {
                    for (row, bits) in Self.digits[digit].enumerated() {
                        for col in 0..<5 {
                            let on = bits & (16 >> col) != 0
                            let radius = pitch * (on ? 0.41 : 0.25)
                            let rect = CGRect(x: x + pitch * CGFloat(col) - radius,
                                              y: (CGFloat(row) + 0.5) * pitch - radius,
                                              width: radius * 2, height: radius * 2)
                            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(on ? 1 : 0.075)))
                        }
                    }
                    x += 6 * pitch
                } else {
                    let dot = CGRect(x: x - pitch * 0.41, y: 6.1 * pitch, width: pitch * 0.82, height: pitch * 0.82)
                    context.fill(Path(ellipseIn: dot), with: .color(.white))
                    if character == "," {
                        var tail = Path()
                        tail.move(to: CGPoint(x: x + pitch * 0.24, y: 6.7 * pitch))
                        tail.addLine(to: CGPoint(x: x - pitch * 0.2, y: 7.4 * pitch))
                        context.stroke(tail, with: .color(.white), lineWidth: pitch * 0.35)
                    }
                    x += 2 * pitch
                }
            }
        }
        .aspectRatio(CGFloat(columns) / 7, contentMode: .fit)
        .frame(maxWidth: CGFloat(columns) * 10, maxHeight: 70)
    }
}
