// Swift 5.9+ | LiquidGlassTheme.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI

// MARK: - Color Tokens & Gradients
enum LiquidTheme {
    static let primaryAccent = Color(red: 0.22, green: 0.45, blue: 0.98)
    static let cyanGlow = Color(red: 0.08, green: 0.78, blue: 0.95)
    static let indigoDeep = Color(red: 0.34, green: 0.26, blue: 0.92)
    static let emerald = Color(red: 0.10, green: 0.74, blue: 0.52)
    static let amber = Color(red: 0.95, green: 0.62, blue: 0.12)
    static let rose = Color(red: 0.92, green: 0.26, blue: 0.36)

    static let cardCornerRadius: CGFloat = 22

    static func specularBorder(colorScheme: ColorScheme) -> LinearGradient {
        let topOpacity: Double = colorScheme == .dark ? 0.42 : 0.75
        let midOpacity: Double = colorScheme == .dark ? 0.14 : 0.28
        let bottomOpacity: Double = colorScheme == .dark ? 0.08 : 0.18
        return LinearGradient(
            colors: [
                Color.white.opacity(topOpacity),
                cyanGlow.opacity(midOpacity),
                Color.white.opacity(bottomOpacity),
                primaryAccent.opacity(midOpacity)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func primaryGradient() -> LinearGradient {
        LinearGradient(
            colors: [primaryAccent, indigoDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Aurora Mesh Background
struct AuroraBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            baseColor
                .ignoresSafeArea()

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                ZStack {
                    RadialGradient(
                        colors: [
                            LiquidTheme.primaryAccent.opacity(colorScheme == .dark ? 0.34 : 0.22),
                            .clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(w, h) * 0.55
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .position(x: w * 0.18, y: h * 0.14)

                    RadialGradient(
                        colors: [
                            LiquidTheme.cyanGlow.opacity(colorScheme == .dark ? 0.26 : 0.20),
                            .clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(w, h) * 0.50
                    )
                    .frame(width: w * 0.9, height: w * 0.9)
                    .position(x: w * 0.88, y: h * 0.28)

                    RadialGradient(
                        colors: [
                            LiquidTheme.indigoDeep.opacity(colorScheme == .dark ? 0.30 : 0.16),
                            .clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(w, h) * 0.52
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .position(x: w * 0.72, y: h * 0.84)

                    RadialGradient(
                        colors: [
                            LiquidTheme.emerald.opacity(colorScheme == .dark ? 0.14 : 0.12),
                            .clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: max(w, h) * 0.42
                    )
                    .frame(width: w * 0.75, height: w * 0.75)
                    .position(x: w * 0.15, y: h * 0.72)
                }
                .blur(radius: 36)
            }
            .ignoresSafeArea()
        }
    }

    private var baseColor: Color {
        colorScheme == .dark
            ? Color(red: 0.05, green: 0.07, blue: 0.12)
            : Color(red: 0.93, green: 0.96, blue: 1.00)
    }
}

// MARK: - Glass Card Modifier
struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = LiquidTheme.cardCornerRadius
    var padding: CGFloat = 16
    var accentStripColor: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)

                    if let accentStripColor {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accentStripColor.opacity(0.28), .clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .mask(
                                VStack(spacing: 0) {
                                    Rectangle().frame(height: 5)
                                    Spacer()
                                }
                            )
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LiquidTheme.specularBorder(colorScheme: colorScheme),
                        lineWidth: 1.1
                    )
            }
            .shadow(
                color: colorScheme == .dark
                    ? Color.black.opacity(0.38)
                    : Color(red: 0.10, green: 0.22, blue: 0.45).opacity(0.10),
                radius: 16,
                x: 0,
                y: 8
            )
    }
}

// MARK: - Floating Glass Pill Modifier
struct FloatingGlassPillModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var isSelected: Bool = false
    var accent: Color = LiquidTheme.primaryAccent

    func body(content: Content) -> some View {
        content
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent, accent.opacity(0.78)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                } else {
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                }
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? Color.white.opacity(0.45)
                            : Color.white.opacity(colorScheme == .dark ? 0.22 : 0.65),
                        lineWidth: 1
                    )
            }
            .shadow(
                color: isSelected
                    ? accent.opacity(0.32)
                    : Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08),
                radius: 10,
                x: 0,
                y: 4
            )
    }
}

// MARK: - Glass Input Field Modifier
struct GlassInputFieldModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.15 : 0.70),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func glassCard(
        cornerRadius: CGFloat = LiquidTheme.cardCornerRadius,
        padding: CGFloat = 16,
        accentStrip: Color? = nil
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding, accentStripColor: accentStrip))
    }

    func floatingGlassPill(isSelected: Bool = false, accent: Color = LiquidTheme.primaryAccent) -> some View {
        modifier(FloatingGlassPillModifier(isSelected: isSelected, accent: accent))
    }

    func glassInput() -> some View {
        modifier(GlassInputFieldModifier())
    }
}

// MARK: - KPI Card View
struct GlassKPICard: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 28, height: 28)
                    .background(accent.opacity(0.14), in: Circle())
                Spacer()
            }
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20, padding: 14, accentStrip: accent)
    }
}

// MARK: - Currency & Date Formatters
enum Formatters {
    private static let vndNumberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.decimalSeparator = ","
        f.maximumFractionDigits = 0
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return f
    }()

    static func vnd(_ amount: Int) -> String {
        let formatted = vndNumberFormatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return "\(formatted) ₫"
    }

    static func vnd(_ amount: Double) -> String {
        vnd(Int(amount.rounded()))
    }

    static func parseDigits(_ text: String) -> Int {
        let digits = text.filter { $0.isNumber }
        return Int(digits) ?? 0
    }

    static func date(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }
}
