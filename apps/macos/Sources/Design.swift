import SwiftUI

// Shared look, matched to NitroUI's tokens (nitro/src/ui/tokens.ts): near-black background,
// grouped #1c1c1e cells with continuous corners, the system font for UI text and Quando
// reserved for display titles over artwork.

extension Color {
    static let gold = Color(red: 232/255, green: 196/255, blue: 120/255)
    static let cinema = Color(red: 10/255, green: 10/255, blue: 11/255)
    static let cell = Color(red: 28/255, green: 28/255, blue: 30/255)
    static let cell2 = Color(red: 44/255, green: 44/255, blue: 46/255)
    static let hairline = Color(red: 84/255, green: 84/255, blue: 88/255).opacity(0.55)
    static let text2 = Color(red: 235/255, green: 235/255, blue: 245/255).opacity(0.6)
    static let text3 = Color(red: 235/255, green: 235/255, blue: 245/255).opacity(0.3)
}

extension Font {
    /// Quando, for display titles over artwork and the wordmark.
    static func heading(_ size: CGFloat) -> Font { .custom("Quando", size: size) }
    /// The system font for every other piece of UI text.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    static let sectionTitle = Font.ui(22, .bold)
}

enum Metrics {
    static let margin: CGFloat = 32
    static let groupRadius: CGFloat = 18
    static let cardRadius: CGFloat = 12
    static let readable: CGFloat = 980
}

/// A bold white 22pt header with an optional quiet trailing action or count.
struct SectionHeader: View {
    let title: String
    var accessory: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let action {
                Button(action: action) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(title).font(.sectionTitle)
                        Image(systemName: "chevron.right").font(.ui(14, .semibold)).foregroundStyle(Color.text2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel(title)
                .accessibilityHint(accessory ?? "View more")
            } else {
                Text(title).font(.sectionTitle).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            if let accessory {
                if let action {
                    Button(accessory, action: action).buttonStyle(PressFeedback())
                        .font(.ui(14)).foregroundStyle(Color.text2)
                } else {
                    Text(accessory).font(.ui(14)).foregroundStyle(Color.text2).monospacedDigit()
                }
            }
        }
        .lineLimit(1)
    }
}

/// An inset group of rows on a #1c1c1e cell, with an optional quiet header and footer.
struct GroupedSection<Content: View>: View {
    var header: String?
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let header {
                Text(header).font(.ui(13)).foregroundStyle(Color.text2).padding(.horizontal, 16)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        if index > 0 { Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.leading, 16) }
                        row
                    }
                }
            }
            .background(Color.cell, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
            if let footer {
                Text(footer).font(.ui(12)).foregroundStyle(Color.text2).padding(.horizontal, 16)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One row inside a GroupedSection: a title, an optional SF Symbol and a trailing control.
struct GroupedRow<Trailing: View>: View {
    let title: String
    var symbol: String?
    var detail: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(Color.text2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(14))
                if let detail {
                    Text(detail).font(.ui(12)).foregroundStyle(Color.text2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .padding(.vertical, detail == nil ? 0 : 6)
    }
}

extension GroupedRow where Trailing == EmptyView {
    init(title: String, symbol: String? = nil, detail: String? = nil) {
        self.init(title: title, symbol: symbol, detail: detail) { EmptyView() }
    }
}

/// A grouped row with a switch, labelled for VoiceOver by its title.
struct ToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        GroupedRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
    }
}

/// A grouped label and value, used for facts such as Status or Birthday.
struct FactRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundStyle(Color.text2).fixedSize()
            Spacer(minLength: 12)
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
        }
        .font(.ui(14))
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// A light list row: thumbnail, title, one quiet metadata line, hover highlight and a hairline below.
struct ListRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String?
    var subtitleTint: Color?
    var separatorInset: CGFloat = 0
    var showsSeparator = true
    let action: () -> Void
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                leading
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.ui(15)).lineLimit(2).multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(.ui(13)).foregroundStyle(subtitleTint ?? Color.text2).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                trailing
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 8)
            .background(hovering ? Color.white.opacity(0.05) : .clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .overlay(alignment: .bottom) {
            if showsSeparator {
                Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.leading, separatorInset + 8)
            }
        }
    }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.ui(13, .semibold)).foregroundStyle(Color.text3).accessibilityHidden(true)
    }
}

extension ListRow where Trailing == Chevron {
    init(title: String, subtitle: String? = nil, subtitleTint: Color? = nil, separatorInset: CGFloat = 0,
         showsSeparator: Bool = true, action: @escaping () -> Void, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, subtitle: subtitle, subtitleTint: subtitleTint, separatorInset: separatorInset,
                  showsSeparator: showsSeparator, action: action, leading: leading) { Chevron() }
    }
}

/// A capsule chip. Selected chips use the accent; others stay neutral.
struct Chip: View {
    let title: String
    var selected = false
    var symbol: String?
    let action: () -> Void
    @Environment(Appearance.self) private var appearance

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if let symbol { Image(systemName: symbol).font(.ui(11, .bold)) }
            }
            .font(.ui(13, .medium))
            .padding(.horizontal, 13).frame(height: 30)
            .foregroundStyle(selected ? appearance.foreground : .white)
            .background(selected ? appearance.accent : Color.cell, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressFeedback())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A centred symbol, title and message with an optional action, for empty and error states.
struct EmptyState<Action: View>: View {
    let symbol: String
    let title: String
    var message: String?
    @ViewBuilder var action: Action

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Color.text2).padding(.bottom, 6)
            Text(title).font(.ui(17, .semibold)).multilineTextAlignment(.center)
            if let message {
                Text(message).font(.ui(13)).foregroundStyle(Color.text2).multilineTextAlignment(.center)
            }
            action.padding(.top, 8)
        }
        .padding(.horizontal, 40).padding(.vertical, 48)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension EmptyState where Action == EmptyView {
    init(symbol: String, title: String, message: String? = nil) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// The prominent accent button used once per screen for the main action.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(Appearance.self) private var appearance
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(15, .semibold))
            .padding(.horizontal, 22).frame(height: 40)
            .foregroundStyle(appearance.foreground)
            .background(appearance.accent.opacity(hovering ? 0.9 : 1), in: Capsule())
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: configuration.isPressed)
    }
}

/// A neutral round icon button, for secondary actions beside the primary one.
struct RoundIconButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(15, .medium))
            .frame(width: size, height: size)
            .background(Color.white.opacity(hovering ? 0.2 : 0.13), in: Circle())
            .contentShape(Circle())
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.65 : 1)
            .onHover { hovering = $0 }
    }
}

/// A neutral capsule for the secondary action beside a primary one.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(15, .semibold))
            .padding(.horizontal, 22).frame(height: 40)
            .background(Color.white.opacity(hovering ? 0.24 : 0.16), in: Capsule())
            .background(.ultraThinMaterial, in: Capsule())
            .contentShape(Capsule())
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
            .onHover { hovering = $0 }
    }
}

/// The capsule search field used on Search, Modules and Adult.
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.text2).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain).font(.ui(15)).focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).buttonStyle(PressFeedback()).foregroundStyle(Color.text2)
            }
        }
        .padding(.horizontal, 14).frame(height: 40)
        .background(Color.cell, in: Capsule())
        .overlay { Capsule().stroke(focused ? appearance.accent.opacity(0.6) : .clear, lineWidth: 1.5) }
    }
}

/// A sheet with a bold title, scrolling grouped content and actions along the bottom edge.
struct SheetScaffold<Content: View, Actions: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ui(20, .bold)).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.ui(13)).foregroundStyle(Color.text2).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(.horizontal, 24).padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            HStack(spacing: 10) { actions }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 24).padding(.vertical, 16)
            .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
        }
        .background(Color.cinema)
        .foregroundStyle(.white)
        .font(.ui(14))
    }
}

/// A thin capsule progress bar in the accent colour.
struct ProgressBar: View {
    let value: Double
    var tint: Color?
    @Environment(Appearance.self) private var appearance

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(tint ?? appearance.accent)
                    .frame(width: proxy.size.width * max(0, min(1, value.isFinite ? value : 0)))
            }
        }
        .frame(height: 5)
    }
}
