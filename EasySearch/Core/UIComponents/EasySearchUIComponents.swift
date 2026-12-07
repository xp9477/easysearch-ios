import SwiftUI
import UIKit

// MARK: - Orbit Design Tokens (Editorial Bento + Selective iOS 26 Glass)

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
        static let lg: CGFloat = 18
        static let xl: CGFloat = 24
        static let bento: CGFloat = 24
        static let full: CGFloat = 999
    }

    static let screenHorizontalPadding: CGFloat = 18
    static let sectionSpacing: CGFloat = Space.lg
    static let rowSpacing: CGFloat = Space.sm
    static let cardCornerRadius: CGFloat = Radius.lg
    static let compactCornerRadius: CGFloat = Radius.md
    static let tileCornerRadius: CGFloat = Radius.lg

    /// Refined adaptive canvas: cool porcelain in Light, deep obsidian-slate in Dark.
    static var appBackground: Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 0.047, green: 0.055, blue: 0.082, alpha: 1.0)
            } else {
                return UIColor(red: 0.957, green: 0.965, blue: 0.984, alpha: 1.0)
            }
        })
    }

    /// Primary elevated card surface with crisp contrast against the canvas.
    static var surface: Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 0.094, green: 0.110, blue: 0.157, alpha: 1.0)
            } else {
                return UIColor.white
            }
        })
    }

    /// Nested / secondary surface inside cards.
    static var elevated: Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 0.133, green: 0.153, blue: 0.212, alpha: 1.0)
            } else {
                return UIColor(red: 0.945, green: 0.957, blue: 0.980, alpha: 1.0)
            }
        })
    }

    static var fill: Color { Color(.tertiarySystemFill) }
    static var quaternaryFill: Color { Color(.quaternarySystemFill) }
    static var separator: Color { Color(.separator) }
    static var elevatedBackground: Color { elevated }
    static var cardBackground: Color { surface }

    static let accent = Color(red: 0.20, green: 0.48, blue: 0.96)
    static let primaryActionFill = Color(red: 0.16, green: 0.42, blue: 0.92)
    static let success = Color(red: 0.13, green: 0.72, blue: 0.45)
    static let warning = Color(red: 0.95, green: 0.58, blue: 0.12)
    static let danger = Color(red: 0.92, green: 0.26, blue: 0.28)

    /// Refined module palette.
    static func moduleColor(for featureID: String) -> Color {
        switch featureID {
        case "uttracker": return Color(red: 0.28, green: 0.42, blue: 0.96)
        case "expense-assistant": return Color(red: 0.94, green: 0.52, blue: 0.14)
        case "qinglong-management": return Color(red: 0.12, green: 0.70, blue: 0.52)
        case "webdav": return Color(red: 0.16, green: 0.56, blue: 0.96)
        case "currency": return Color(red: 0.08, green: 0.66, blue: 0.74)
        case "utilities": return .secondary
        case "hidden-space": return Color(red: 0.56, green: 0.34, blue: 0.94)
        default: return accent
        }
    }
}

// MARK: - Ambient Canvas Backdrop

/// Subtle editorial backdrop: gives depth and gentle light falloff without visual noise.
struct OrbitCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            ESUI.appBackground

            GeometryReader { proxy in
                let width = proxy.size.width
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                ESUI.accent.opacity(colorScheme == .dark ? 0.16 : 0.08),
                                Color.indigo.opacity(colorScheme == .dark ? 0.06 : 0.03),
                                .clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: width * 0.72
                        )
                    )
                    .frame(width: width * 1.2, height: width * 1.2)
                    .offset(x: width * 0.22, y: -width * 0.45)
                    .allowsHitTesting(false)
            }
        }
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
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.34, bounce: 0.08)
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

// MARK: - Button Style

struct ESCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var haptics: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.982 : 1))
            .animation(reduceMotion ? nil : ESMotion.press, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                guard haptics, isPressed else { return }
                ESHaptics.tap()
            }
    }
}

// MARK: - Card & Surface Modifiers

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
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            tint.opacity(colorScheme == .dark ? 0.14 : 0.07),
                                            .clear
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                    }
                    .shadow(
                        color: .black.opacity(colorScheme == .dark ? 0.24 : 0.045),
                        radius: colorScheme == .dark ? 16 : 14,
                        x: 0,
                        y: colorScheme == .dark ? 8 : 5
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.085)
                            : Color.black.opacity(0.055),
                        lineWidth: 0.75
                    )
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
                        .font(.body.weight(.semibold))
                }
                Text(title)
                    .font(.body.weight(.semibold))
            }
            .padding(.vertical, ESUI.Space.xs)
            .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(.glassProminent)
        .disabled(!enabled)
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
                .fill(
                    LinearGradient(
                        colors: [
                            color.opacity(0.18),
                            color.opacity(0.09)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                        .strokeBorder(color.opacity(0.18), lineWidth: 0.6)
                )

            Image(systemName: systemName)
                .font(.system(size: size * 0.43, weight: .semibold))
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
            .background(Capsule().fill(tone.color.opacity(0.12)))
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
                .fill(tone.color.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: ESUI.cardCornerRadius, style: .continuous)
                .stroke(tone.color.opacity(0.20), lineWidth: 0.6)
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
