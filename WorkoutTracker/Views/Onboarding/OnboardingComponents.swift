import SwiftUI

/// One page of the setup: a header, the page's controls and its buttons. On a phone the page
/// scrolls in one column with the buttons pinned below. Wider than tall, as on iPad in landscape
/// or the open inner display of iPhone Duo, the header sits in one column and the controls with
/// their buttons in the other, with the gap on the fold so nothing lands on the crease.
struct OnboardingPage<Content: View, Actions: View>: View {
    let title: Text
    var subtitle: Text?
    var symbol: String?
    var titleFocus: AccessibilityFocusState<Bool>.Binding
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions

    /// Keeps a single column readable on iPad in portrait.
    static var maxWidth: CGFloat { 560 }

    @State private var layout = ColumnLayout.single
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 64

    var body: some View {
        Group {
            if layout.isSingle {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        header
                        controls
                    }
                    .frame(maxWidth: Self.maxWidth, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    actionBar
                        .frame(maxWidth: Self.maxWidth)
                        .frame(maxWidth: .infinity)
                        .background(Theme.background)
                }
            } else {
                HStack(alignment: .top, spacing: layout.gap) {
                    ScrollView {
                        header
                            .padding(.horizontal, 32)
                            .padding(.top, 40)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minWidth: layout.leadingWidth, maxWidth: layout.leadingWidth ?? .infinity, maxHeight: .infinity, alignment: .top)

                    ScrollView {
                        controls
                            .frame(maxWidth: Self.maxWidth, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.top, 40)
                            .padding(.bottom, 24)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .safeAreaInset(edge: .bottom) {
                        actionBar
                            .frame(maxWidth: Self.maxWidth)
                            .frame(maxWidth: .infinity)
                            .background(Theme.background)
                    }
                    .frame(minWidth: layout.trailingWidth, maxWidth: layout.trailingWidth ?? .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
        }
        // Only the size and the fold's position matter, so scrolling never changes it.
        .onGeometryChange(for: ColumnLayout.self) { proxy in
            proxy.size.width > proxy.size.height ? ColumnLayout(proxy) : .single
        } action: { layout = $0 }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: symbolSize * 0.45, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: symbolSize, height: symbolSize)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: symbolSize * 0.28, style: .continuous))
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
            title
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(titleFocus)
            if let subtitle {
                subtitle
                    .font(.body)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
    }

    private var actionBar: some View {
        VStack(spacing: 6, content: actions)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
    }
}

/// A selectable option: a phase, a program template. Selected, it can show extra controls below.
struct ChoiceCard<Expanded: View>: View {
    let title: Text
    var subtitle: Text?
    var detail: Text?
    /// Shown on the trailing side, such as a phase's sets and reps.
    var value: Text?
    var badge: Text?
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder var expanded: () -> Expanded

    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility text sizes the value moves under the title, leaving the text the full width.
    private var stacksValue: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: action) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let badge {
                            badge
                                .font(.caption.weight(.bold))
                                .textCase(.uppercase)
                                .foregroundStyle(Theme.accent)
                        }
                        title
                            .font(.headline)
                            .foregroundStyle(.white)
                        if stacksValue, let value {
                            valueText(value)
                        }
                        if let subtitle {
                            subtitle
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                        }
                        if let detail {
                            detail
                                .font(.footnote)
                                .foregroundStyle(Theme.tertiaryText)
                                .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !stacksValue, let value {
                        valueText(value)
                    }
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
                        .accessibilityHidden(true)
                }
                .padding(18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)

            if isSelected {
                expanded()
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
            }
        }
        .background(isSelected ? Theme.raised : Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(isSelected ? Theme.accent.opacity(0.7) : .clear, lineWidth: 1.5)
        }
    }
}

extension ChoiceCard {
    private func valueText(_ value: Text) -> some View {
        value
            .font(.headline.monospacedDigit())
            .foregroundStyle(isSelected ? Theme.accent : Theme.secondaryText)
    }
}

extension ChoiceCard where Expanded == EmptyView {
    init(title: Text, subtitle: Text? = nil, detail: Text? = nil, value: Text? = nil, badge: Text? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, detail: detail, value: value, badge: badge, isSelected: isSelected, action: action) {
            EmptyView()
        }
    }
}

/// An icon with a title and a line of text, read by VoiceOver as one element.
struct FeatureRow<Accessory: View>: View {
    let symbol: String
    let title: Text
    let text: Text
    @ViewBuilder var accessory: () -> Accessory

    @ScaledMetric(relativeTo: .title3) private var iconSize: CGFloat = 44

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: iconSize, height: iconSize)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    title
                        .font(.headline)
                    text
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                accessory()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .card(radius: 22)
        .accessibilityElement(children: .contain)
    }
}

extension FeatureRow where Accessory == EmptyView {
    init(symbol: String, title: Text, text: Text) {
        self.init(symbol: symbol, title: title, text: text) { EmptyView() }
    }
}

/// Dots showing how far along the setup is.
struct StepProgress: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? Theme.accent : Theme.raised)
                    .frame(width: index == current ? 20 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(current + 1) of \(total)"))
    }
}
