import SwiftUI

enum MehoTheme {
    static let accent = Color(red: 0.16, green: 0.48, blue: 0.96)
    static let emerald = Color(red: 0.14, green: 0.72, blue: 0.45)
    static let amber = Color(red: 0.92, green: 0.62, blue: 0.12)
    static let crimson = Color(red: 0.88, green: 0.28, blue: 0.26)
    static let violet = Color(red: 0.52, green: 0.36, blue: 0.92)

    static let cardRadius: CGFloat = 18
    static let pillRadius: CGFloat = 10

    static func canvasBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.08, green: 0.09, blue: 0.11)
            : Color(red: 0.95, green: 0.96, blue: 0.98)
    }

    static func cardSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.13, green: 0.14, blue: 0.17)
            : Color.white
    }

    static func popoverSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.17, green: 0.18, blue: 0.22)
            : Color(red: 0.99, green: 0.99, blue: 1.0)
    }

    static func hairlineRim(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.14)
            : Color(red: 0.15, green: 0.14, blue: 0.12).opacity(0.12)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.15, green: 0.14, blue: 0.12).opacity(0.09)
    }

    static func delayColor(_ ms: Int) -> Color {
        if ms <= 0 { return .secondary }
        if ms < 160 { return emerald }
        if ms < 400 { return amber }
        return crimson
    }
}

struct MehoCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: MehoTheme.cardRadius, style: .continuous)
                    .fill(MehoTheme.cardSurface(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MehoTheme.cardRadius, style: .continuous)
                    .strokeBorder(MehoTheme.hairlineRim(scheme), lineWidth: 1)
            )
    }
}
