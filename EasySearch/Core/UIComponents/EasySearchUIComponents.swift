import SwiftUI
import UIKit

// MARK: - Atelier Paper Design Tokens (Light: Warm Alabaster Paper · Dark: Matte Obsidian)

enum ESUI {
    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 40
        static let huge: CGFloat = 48
    }

    enum Radius {
        static let xs: CGFloat = 8
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 20
        static let xl: CGFloat = 26
        static let bento: CGFloat = 26
        static let full: CGFloat = 999
    }

    static let screenHorizontalPadding: CGFloat = 22
    static let sectionSpacing: CGFloat = Space.lg
    static let rowSpacing: CGFloat = Space.sm
    static let cardCornerRadius: CGFloat = Radius.xl
    static let compactCornerRadius: CGFloat = Radius.md
    static let tileCornerRadius: CGFloat = Radius.xl

    private static func adaptive(
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
    }

    /// Warm alabaster paper (#F4F2EC) in Light, matte obsidian (#0F0F0E) in Dark.
    static var appBackground: Color {
        adaptive(
            light: (0.957, 0.949, 0.925, 1.0),
            dark: (0.059, 0.059, 0.055, 1.0)
        )
    }

    /// Ivory paper surface (#FDFCF9) in Light, warm charcoal (#181715) in Dark.
    static var surface: Color {
        adaptive(
            light: (0.992, 0.988, 0.976, 1.0),
            dark: (0.094, 0.090, 0.082, 1.0)
        )
    }

    /// Subtle elevated stone surface (#EDEAE2 / #22201D).
    static var elevated: Color {
        adaptive(
            light: (0.929, 0.918, 0.886, 1.0),
            dark: (0.133, 0.125, 0.114, 1.0)
        )
    }

    static var inkPrimary: Color {
        adaptive(
            light: (0.094, 0.090, 0.082, 1.0),
            dark: (0.953, 0.945, 0.922, 1.0)
        )
    }

    static var inkSecondary: Color {
        adaptive(
            light: (0.471, 0.455, 0.424, 1.0),
            dark: (0.557, 0.541, 0.502, 1.0)
        )
    }

    static var inkTertiary: Color {
        adaptive(
            light: (0.671, 0.651, 0.616, 1.0),
            dark: (0.369, 0.357, 0.329, 1.0)
        )
    }

    static var hairline: Color {
        adaptive(
            light: (0.094, 0.090, 0.082, 0.075),
            dark: (1.000, 0.973, 0.922, 0.090)
        )
    }

    static var sage: Color {
        adaptive(
            light: (0.184, 0.435, 0.333, 1.0),
            dark: (0.322, 0.718, 0.533, 1.0)
        )
    }

    static var terracotta: Color {
        adaptive(
            light: (0.722, 0.325, 0.165, 1.0),
            dark: (0.878, 0.478, 0.373, 1.0)
        )
    }

    static var fill: Color { Color(.tertiarySystemFill) }
    static var quaternaryFill: Color { Color(.quaternarySystemFill) }
    static var separator: Color { hairline }
    static var elevatedBackground: Color { elevated }
    static var cardBackground: Color { surface }

    static var accent: Color { sage }
    static var primaryActionFill: Color { inkPrimary }
    static var success: Color { sage }
    static var warning: Color { terracotta }
    static let danger = Color(red: 0.85, green: 0.25, blue: 0.24)

    /// Restrained module accent tokens.
    static func moduleColor(for featureID: String) -> Color {
        switch featureID {
        case "uttracker": return sage
        case "expense-assistant": return terracotta
        case "qinglong-management": return sage
        case "webdav": return inkPrimary
        case "utilities": return inkSecondary
        case "hidden-space": return Color(red: 0.46, green: 0.36, blue: 0.72)
        default: return sage
        }
    }
}

// MARK: - Pure Paper Backdrop

struct OrbitCanvasBackground: View {
    var body: some View {
        ESUI.appBackground
            .ignoresSafeArea()
    }
}

// MARK: - Haptics

enum ESHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// MARK: - Motion

enum ESMotion {
    private static var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    static var press: Animation {
        .easeOut(duration: 0.14)
    }

    static var quick: Animation {
        reduceMotion ? .linear(duration: 0.12) : .spring(duration: 0.24, bounce: 0)
    }

    static var content: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.08)
    }

    static var value: Animation {
        reduceMotion ? .linear(duration: 0.16) : .spring(duration: 0.45, bounce: 0)
    }

    static var appear: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .bottom))
    }

    static var reduceMotionSafeTopBanner: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .top))
    }

    static var pop: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.96))
    }
}

// MARK: - Button Styles

struct ESCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var haptics: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.94 : 1)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.985 : 1))
            .animation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.15), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                guard haptics, isPressed else { return }
                ESHaptics.tap()
            }
    }
}

struct AtelierCardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var haptics: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.96 : 1)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.985 : 1))
            .animation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.15), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                guard haptics, isPressed else { return }
                ESHaptics.tap()
            }
    }
}

// MARK: - Paper Surface Modifiers

private struct OrbitSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let tint: Color?

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ESUI.surface)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(tint.opacity(colorScheme == .dark ? 0.08 : 0.04))
                        }
                    }
                    .shadow(
                        color: .black.opacity(colorScheme == .dark ? 0.28 : 0.045),
                        radius: colorScheme == .dark ? 22 : 28,
                        x: 0,
                        y: 12
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ESUI.hairline, lineWidth: 0.75)
            }
    }
}

extension View {
    func esScreenBackground() -> some View {
        background(OrbitCanvasBackground())
    }

    func esBottomTabPadding(_ extra: CGFloat = 0) -> some View {
        padding(.bottom, extra)
    }

    func orbitBentoCard(
        padding: CGFloat = ESUI.Space.lg,
        cornerRadius: CGFloat = ESUI.Radius.bento,
        tint: Color? = nil
    ) -> some View {
        self.padding(padding)
            .modifier(OrbitSurfaceModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func esCard(
        padding: CGFloat = ESUI.Space.md,
        cornerRadius: CGFloat = ESUI.cardCornerRadius
    ) -> some View {
        self.padding(padding)
            .modifier(OrbitSurfaceModifier(cornerRadius: cornerRadius, tint: nil))
    }

    func esSurface(cornerRadius: CGFloat = ESUI.cardCornerRadius) -> some View {
        modifier(OrbitSurfaceModifier(cornerRadius: cornerRadius, tint: nil))
    }
}

// MARK: - Navigation Row

struct ESNavigationRow: View {
    let title: String
    let icon: String
    let color: Color
    var status: String? = nil
    var needsAttention = false
    var showsChevron = false

    var body: some View {
        HStack(spacing: ESUI.Space.sm) {
            ESFeatureIcon(systemName: icon, color: color, size: 32)
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: ESUI.Space.sm) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    if let status {
                        statusLabel(status).fixedSize(horizontal: true, vertical: false)
                    }
                }

                VStack(alignment: .leading, spacing: ESUI.Space.xs) {
                    Text(title)
                        .font(.body.weight(.medium))
                    if let status { statusLabel(status) }
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func statusLabel(_ status: String) -> some View {
        Text(status)
            .font(.subheadline)
            .foregroundStyle(needsAttention ? ESUI.warning : Color.secondary)
    }
}

// MARK: - Module Tile

struct ESModuleTile: View {
    let title: String
    var summary: String? = nil
    var systemImage: String
    var featureID: String
    var status: FeatureStatusSummary? = nil
    var badgeCount: Int? = nil
    var isWide: Bool = false
    var customIcon: AnyView? = nil

    var body: some View {
        let color = ESUI.moduleColor(for: featureID)

        HStack(spacing: ESUI.Space.sm) {
            if let customIcon {
                customIcon
            } else {
                ESFeatureIcon(systemName: systemImage, color: color, size: 40)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if let status {
                    Text(status.text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            if let badgeCount, badgeCount > 0 {
                Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(ESUI.danger))
            } else if let status, status.kind != .ready && status.kind != .empty {
                ESStatusBadge(text: status.text, tone: .from(kind: status.kind))
            }
        }
        .padding(.horizontal, ESUI.Space.md)
        .padding(.vertical, ESUI.Space.sm + 2)
        .frame(maxWidth: .infinity, minHeight: isWide ? 56 : 64, alignment: .leading)
        .esSurface(cornerRadius: ESUI.tileCornerRadius)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabelText)
    }

    private var accessibilityLabelText: String {
        if let badgeCount, badgeCount > 0 {
            return "\(title)，\(badgeCount)"
        }
        if let status {
            return "\(title)，\(status.text)"
        }
        return title
    }
}

// MARK: - Module Hero

struct ESModuleHero: View {
    let title: String
    var subtitle: String?
    var featureID: String
    var systemImage: String

    var body: some View {
        let color = ESUI.moduleColor(for: featureID)

        HStack(spacing: ESUI.Space.md) {
            ESFeatureIcon(systemName: systemImage, color: color, size: 48)

            VStack(alignment: .leading, spacing: ESUI.Space.xxs) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .esCard()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Primary CTA

struct ESPrimaryCTA: View {
    let title: String
    var systemImage: String? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: ESUI.Space.xs) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(ESUI.surface)
            .padding(.horizontal, ESUI.Space.lg)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                Capsule()
                    .fill(enabled ? ESUI.inkPrimary : ESUI.inkTertiary.opacity(0.45))
            )
        }
        .buttonStyle(AtelierCardPressStyle(haptics: enabled))
        .disabled(!enabled)
    }
}

// MARK: - Horological 40-Tick Scale

struct HorologicalScaleView: View {
    let currentProgress: Double
    var previewProgress: Double? = nil
    var targetRatio: Double = 0.7

    private let totalTicks = 40

    var body: some View {
        let clampedCurrent = min(max(currentProgress, 0), 1)
        let currentIndex = Int((clampedCurrent * Double(totalTicks - 1)).rounded())
        let previewIndex = previewProgress.map {
            Int((min(max($0, 0), 1) * Double(totalTicks - 1)).rounded())
        } ?? currentIndex
        let targetIndex = Int((targetRatio * Double(totalTicks - 1)).rounded())

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<totalTicks, id: \.self) { index in
                    let isTarget = index == targetIndex
                    let isLogged = index <= currentIndex
                    let isPreviewDelta = index > currentIndex && index <= previewIndex
                    let height: CGFloat = isTarget ? 26 : (index % 5 == 0 ? 16 : 11)

                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(tickColor(isTarget: isTarget, isLogged: isLogged, isPreviewDelta: isPreviewDelta))
                        .frame(width: isTarget ? 2 : 1.5, height: height)

                    if index < totalTicks - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 26, alignment: .bottom)
            .animation(ESMotion.quick, value: previewIndex)
            .animation(ESMotion.value, value: currentIndex)

            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    Text("0%")
                        .font(.system(size: 10))
                        .foregroundStyle(ESUI.inkTertiary)
                        .position(x: 10, y: 6)

                    Text("70% 目标线")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ESUI.sage)
                        .position(x: width * targetRatio, y: 6)

                    Text("100%")
                        .font(.system(size: 10))
                        .foregroundStyle(ESUI.inkTertiary)
                        .position(x: max(18, width - 14), y: 6)
                }
            }
            .frame(height: 14)
        }
    }

    private func tickColor(isTarget: Bool, isLogged: Bool, isPreviewDelta: Bool) -> Color {
        if isPreviewDelta { return ESUI.sage }
        if isTarget { return ESUI.sage }
        if isLogged { return ESUI.inkPrimary }
        return ESUI.inkTertiary.opacity(0.32)
    }
}

// MARK: - Atelier Segmented Control

struct AtelierSegmentedControl<SelectionValue: Hashable>: View {
    struct Option: Identifiable {
        let value: SelectionValue
        let title: String
        var count: Int? = nil
        var id: SelectionValue { value }
    }

    let options: [Option]
    @Binding var selection: SelectionValue
    @Namespace private var pillNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let isSelected = option.value == selection
                Button {
                    guard !isSelected else { return }
                    ESHaptics.selection()
                    withAnimation(reduceMotion ? nil : ESMotion.quick) {
                        selection = option.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(option.title)
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? ESUI.inkPrimary : ESUI.inkSecondary)

                        if let count = option.count {
                            Text("\(count)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(isSelected ? ESUI.sage : ESUI.inkTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(ESUI.surface)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(ESUI.hairline, lineWidth: 0.75)
                                )
                                .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
                                .matchedGeometryEffect(id: "atelier-segment", in: pillNamespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(ESUI.elevated)
        )
        .overlay(
            Capsule()
                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
        )
    }
}

// MARK: - Section Header

struct ESSectionHeader: View {
    let title: String
    var subtitle: String?
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ESUI.Space.sm) {
            VStack(alignment: .leading, spacing: ESUI.Space.xxs) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: ESUI.Space.xs)

            if let trailing, !trailing.isEmpty {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Feature Icon

struct ESFeatureIcon: View {
    let systemName: String
    var color: Color = .accentColor
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(color.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                        .strokeBorder(color.opacity(0.16), lineWidth: 0.6)
                )

            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Status Badge

struct ESStatusBadge: View {
    enum Tone: Equatable {
        case neutral
        case accent
        case success
        case warning
        case danger

        var color: Color {
            switch self {
            case .neutral: return .secondary
            case .accent: return ESUI.accent
            case .success: return ESUI.success
            case .warning: return ESUI.warning
            case .danger: return ESUI.danger
            }
        }

        static func from(kind: FeatureStatusKind) -> Tone {
            switch kind {
            case .ready: return .success
            case .needsConfiguration, .needsAuthorization, .attentionNeeded: return .warning
            case .empty: return .neutral
            case .processing: return .accent
            case .offlineOrUnavailable, .recoverableFailure: return .danger
            }
        }
    }

    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tone.color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(tone.color.opacity(0.11)))
            .overlay(
                Capsule()
                    .stroke(tone.color.opacity(0.18), lineWidth: 0.5)
            )
            .lineLimit(1)
    }
}

// MARK: - Banner

typealias ESInfoBanner = ESStatusBanner
typealias ESStatusPill = ESStatusBadge

struct ESStatusBanner: View {
    let title: String
    var message: String?
    var systemImage: String = "info.circle"
    var tone: ESStatusBadge.Tone = .accent

    var body: some View {
        HStack(alignment: .top, spacing: ESUI.Space.sm) {
            Image(systemName: systemImage)
                .font(.title3.weight(.medium))
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: ESUI.Space.xxs) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                if let message, !message.isEmpty {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(ESUI.Space.md)
        .background(
            RoundedRectangle(cornerRadius: ESUI.cardCornerRadius, style: .continuous)
                .fill(tone.color.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: ESUI.cardCornerRadius, style: .continuous)
                .stroke(tone.color.opacity(0.18), lineWidth: 0.6)
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty / Loading / Error

struct ESEmptyState: View {
    let title: String
    var message: String?
    var systemImage: String = "tray"
    var actionTitle: String?
    var action: (() -> Void)?
    var minHeight: CGFloat? = nil

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let message, !message.isEmpty {
                Text(message)
            }
        } actions: {
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: minHeight)
    }
}

struct ESLoadingState: View {
    var message: String = "加载中…"

    var body: some View {
        VStack(spacing: ESUI.Space.sm) {
            ProgressView()
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, ESUI.Space.xxl)
        .accessibilityElement(children: .combine)
    }
}

struct ESErrorState: View {
    let title: String
    var message: String?
    var retryTitle: String = "重试"
    var retry: (() -> Void)?

    var body: some View {
        ESEmptyState(
            title: title,
            message: message,
            systemImage: "exclamationmark.triangle",
            actionTitle: retry == nil ? nil : retryTitle,
            action: retry
        )
    }
}

struct ESNeedsSetupState: View {
    let title: String
    var message: String?
    var actionTitle: String = "去配置"
    var action: (() -> Void)?

    var body: some View {
        ESEmptyState(
            title: title,
            message: message,
            systemImage: "slider.horizontal.3",
            actionTitle: action == nil ? nil : actionTitle,
            action: action
        )
    }
}

// MARK: - Feature Entry Row

struct ESFeatureEntryRow: View {
    let title: String
    var summary: String?
    var systemImage: String
    var color: Color = .accentColor
    var status: FeatureStatusSummary?
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: ESUI.Space.sm) {
            ESFeatureIcon(systemName: systemImage, color: color, size: 40)

            VStack(alignment: .leading, spacing: ESUI.Space.xxs) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: ESUI.Space.xs)

            if let status {
                ESStatusBadge(text: status.text, tone: .from(kind: status.kind))
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(ESUI.Space.md)
        .esSurface()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Settings Row

struct ESSettingsRow: View {
    let title: String
    var subtitle: String?
    var systemImage: String?
    var iconColor: Color = .accentColor
    var statusText: String?
    var statusTone: ESStatusBadge.Tone = .neutral
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: ESUI.Space.sm) {
            if let systemImage {
                ESFeatureIcon(systemName: systemImage, color: iconColor, size: 32)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: ESUI.Space.sm)

            if let statusText, !statusText.isEmpty {
                ESStatusBadge(text: statusText, tone: statusTone)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, ESUI.Space.md)
        .padding(.vertical, ESUI.Space.sm)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .esSurface()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Value Row

struct ESValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ESUI.Space.sm) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: ESUI.Space.xs)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
    }
}
