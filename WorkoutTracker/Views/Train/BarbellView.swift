import SwiftUI

/// One side of the bar, from the shoulder to the end of the sleeve.
struct BarbellView: View {
    let plates: [Double]
    let unit: WeightUnit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var faceOn = false
    @State private var loaded: [Double] = []

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.76)) {
                faceOn.toggle()
            }
        } label: {
            Sleeve(weights: loaded, unit: unit, turn: faceOn ? 1 : 0)
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "rotate.3d")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 26)
                        .padding(.bottom, 6)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rotate barbell")
        .task(id: plates) {
            guard !reduceMotion, plates.count <= 12 else {
                loaded = plates
                return
            }
            // Scrubbing past a weight shouldn't load every intermediate stack.
            try? await Task.sleep(for: .milliseconds(85))
            guard !Task.isCancelled else { return }
            let kept = zip(loaded, plates).prefix(while: ==).count
            if loaded.count > kept {
                withAnimation(.easeIn(duration: 0.20)) { loaded.removeLast(loaded.count - kept) }
                try? await Task.sleep(for: .milliseconds(200))
            }
            for weight in plates.dropFirst(kept) {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.42, bounce: 0.12)) { loaded.append(weight) }
                try? await Task.sleep(for: .milliseconds(75))
            }
        }
    }
}

private struct Plate {
    let weight: Double
    let color: Color
    let radius: CGFloat
    let thickness: CGFloat
    var offset: CGFloat = 0
    var nextRadius: CGFloat = 0

    init(_ weight: Double, unit: WeightUnit) {
        self.weight = weight
        let sizes: [Double] = unit == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25] : [55, 45, 35, 25, 10, 5, 2.5]
        let index = sizes.firstIndex(where: { weight >= $0 }) ?? sizes.count
        color = [Color(red: 0.88, green: 0.17, blue: 0.14), .blue,
                 Color(red: 1, green: 0.67, blue: 0.05), Color(red: 0.38, green: 0.77, blue: 0.15),
                 Color(white: 0.78), Color(white: 0.52), Color(white: 0.72), Color(white: 0.4)][index]
        radius = [1, 0.93, 0.85, 0.71, 0.55, 0.45, 0.36, 0.30][index]
        thickness = [0.31, 0.28, 0.255, 0.22, 0.175, 0.145, 0.12, 0.11][index]
    }
}

private struct Sleeve: View, Animatable {
    let weights: [Double]
    let unit: WeightUnit
    var turn: Double
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    private var stack: [Plate] {
        var plates = weights.map { Plate($0, unit: unit) }
        for index in plates.indices.dropFirst() {
            let previous = plates[index - 1]
            plates[index].offset = previous.offset + previous.thickness
            plates[index - 1].nextRadius = plates[index].radius
        }
        return plates
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let radius = min(proxy.size.height * 0.47, width * 0.31)
            let plates = stack
            let span = plates.last.map { $0.offset + $0.thickness } ?? 0
            let length = min(radius, width * 0.53 / max(span, 1))
            // Orthographic projection of the sleeve axis and the circular plate faces.
            let axis = cos(turn * .pi / 2)
            let face = sin(turn * .pi / 2)
            let shoulder = width * 0.5 - width * 0.21 * axis
            let end = shoulder + width * 0.60 * axis
            ZStack {
                Canvas { context, size in
                    context.translateBy(x: shoulder, y: size.height / 2)
                    let shaft = width * axis
                    let collar = radius * 0.14 * axis
                    Self.steel(&context, from: -shaft, to: 0, radius: radius * 0.055)
                    Self.steel(&context, from: -collar, to: 0, radius: radius * 0.20)
                    Self.steel(&context, from: 0, to: end - shoulder, radius: radius * 0.09)
                }
                .zIndex(-1)
                if plates.count > 12 {
                    // A custom inventory of tiny plates can produce hundreds of discs.
                    // Batch them in a single pass instead of creating a layer for each.
                    Canvas { context, size in
                        for plate in plates {
                            var layer = context
                            layer.translateBy(x: shoulder + plate.offset * length * axis, y: size.height / 2)
                            Self.draw(&layer, plate: plate, unit: unit, radius: radius * plate.radius,
                                      depth: plate.thickness * length * axis, face: face)
                        }
                    }
                } else {
                    ForEach(plates.indices, id: \.self) { index in
                        let plate = plates[index]
                        Canvas { context, size in
                            context.translateBy(x: shoulder + plate.offset * length * axis, y: size.height / 2)
                            Self.draw(&context, plate: plate, unit: unit, radius: radius * plate.radius,
                                      depth: plate.thickness * length * axis, face: face)
                        }
                        .id(plate.weight)
                        .zIndex(1 + Double(index))
                        .transition(face > 0.95
                            ? .scale(scale: 1.35).combined(with: .opacity)
                            : .offset(x: width * axis))
                    }
                }
                Canvas { context, size in
                    context.translateBy(x: shoulder + span * length * axis, y: size.height / 2)
                    let remaining = end - shoulder - span * length * axis
                    let hub = radius * 0.09
                    if face > 0.01 { Self.steel(&context, from: 0, to: remaining, radius: hub) }
                    context.translateBy(x: remaining, y: 0)
                    context.scaleBy(x: max(0.001, face), y: 1)
                    Self.ring(&context, radius: hub, color: .gray)
                    context.fill(Path(ellipseIn: CGRect(x: -hub * 0.45, y: -hub * 0.45, width: hub * 0.9, height: hub * 0.9)), with: .color(.black))
                }
                .zIndex(20)
            }
        }
    }

    private static func steel(_ context: inout GraphicsContext, from start: CGFloat, to end: CGFloat, radius: CGFloat) {
        guard end > start else { return }
        let rect = CGRect(x: start, y: -radius, width: end - start, height: 2 * radius)
        context.fill(Path(roundedRect: rect, cornerRadius: min(3, rect.width / 5)), with: .linearGradient(
            Gradient(colors: [.gray, .white, Color(white: 0.65), Color(white: 0.28), Color(white: 0.6)]),
            startPoint: CGPoint(x: 0, y: -radius), endPoint: CGPoint(x: 0, y: radius)))
    }

    private static func draw(_ context: inout GraphicsContext, plate: Plate, unit: WeightUnit,
                             radius r: CGFloat, depth: CGFloat, face: CGFloat) {
        let color = plate.color
        let rim = max(min(1, depth / 4), r * face)
        let body = CGRect(x: -rim, y: -r, width: depth + 2 * rim, height: 2 * r)
        let outline = Path(roundedRect: body, cornerSize: CGSize(width: rim, height: max(5, r * min(1, face * 6))))
        let dark = color.mix(with: .black, by: 0.56)
        let light = color.mix(with: .white, by: 0.48)
        context.fill(outline, with: .linearGradient(Gradient(stops: [
            .init(color: dark, location: 0), .init(color: color, location: 0.10),
            .init(color: light, location: 0.24), .init(color: color, location: 0.36),
            .init(color: dark, location: 0.79), .init(color: color.mix(with: .black, by: 0.8), location: 0.94),
            .init(color: dark, location: 1)
        ]), startPoint: CGPoint(x: 0, y: -r), endPoint: CGPoint(x: 0, y: r)))
        context.stroke(outline, with: .color(.black.opacity(0.7)), lineWidth: min(1, depth * 0.25))
        // Recessed grooves along the circumference.
        if depth > 5 {
            for fraction in [0.26, 0.75] {
                let x = depth * fraction
                var groove = Path()
                groove.addArc(center: CGPoint(x: 0, y: 0), radius: r,
                              startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                let path = groove.applying(.init(a: face, b: 0, c: 0, d: 1, tx: x, ty: 0))
                context.stroke(path, with: .color(.black.opacity(0.36)), lineWidth: 1)
                context.stroke(path.offsetBy(dx: 0.8, dy: 0), with: .color(.white.opacity(0.18)), lineWidth: 0.7)
            }
        }
        guard face > 0.01 else { return }
        context.translateBy(x: depth, y: 0)
        context.scaleBy(x: face, y: 1)
        ring(&context, radius: r, color: color)
        // Keep the stamp inside the exposed band when the next plate is nearly as tall.
        let inner = max(0.70, plate.nextRadius / plate.radius)
        let size = min(11, r * (0.93 - inner) * 0.65)
        if size >= 4 {
            let label = Text(verbatim: "\(plate.weight.formatted(.number.locale(.app))) \(unit.rawValue.uppercased())")
                .font(.system(size: size, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
            for _ in 0..<2 {
                context.draw(label, at: CGPoint(x: 0, y: -r * (inner + 0.93) / 2))
                context.rotate(by: .degrees(180))
            }
        }
        ring(&context, radius: min(29, r * 0.60), color: Color(white: 0.70))
    }

    private static func ring(_ context: inout GraphicsContext, radius r: CGFloat, color: Color) {
        let rect = CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)
        let path = Path(ellipseIn: rect)
        let dark = color.mix(with: .black, by: 0.55)
        let highlight = color.mix(with: .white, by: 0.47)
        context.fill(path, with: .conicGradient(Gradient(colors: [
            color, dark, color, highlight, color, dark, color, highlight, color
        ]), center: .zero, angle: .degrees(15)))
        context.stroke(path, with: .color(.black.opacity(0.8)), lineWidth: 1)
        context.stroke(Path(ellipseIn: rect.insetBy(dx: r * 0.045, dy: r * 0.045)), with: .color(.white.opacity(0.30)), lineWidth: 1)
        context.stroke(Path(ellipseIn: rect.insetBy(dx: r * 0.065, dy: r * 0.065)), with: .color(.black.opacity(0.5)), lineWidth: 1)
    }
}
