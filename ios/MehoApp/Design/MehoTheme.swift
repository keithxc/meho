import SwiftUI
import UIKit

/// Nib-inspired quiet editorial design tokens:
/// Continuous paper/obsidian canvas, crisp 0.5pt hairline dividers, zero card boxes,
/// monospaced light telemetry numerals, and one restrained emerald live accent.
enum MehoTheme {
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.067, blue: 0.078, alpha: 1) // #111114
            : UIColor(red: 0.980, green: 0.973, blue: 0.953, alpha: 1) // #FAF8F3 warm paper
    })

    static let ink = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white
            : UIColor(red: 0.090, green: 0.090, blue: 0.102, alpha: 1) // #17171A
    })

    static let secondary = Color(uiColor: .secondaryLabel)
    static let separator = ink.opacity(0.12)
    static let subtleFill = ink.opacity(0.045)

    // Single primary live accent (matching the icon's floating emerald dot).
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.118, green: 0.816, blue: 0.533, alpha: 1) // #1ED088
            : UIColor(red: 0.086, green: 0.702, blue: 0.455, alpha: 1) // #16B374
    })

    static let emerald = accent
    static let amber = Color(red: 0.88, green: 0.58, blue: 0.10)
    static let crimson = Color(red: 0.85, green: 0.25, blue: 0.24)
    static let violet = ink

    static let cardRadius: CGFloat = 18
    static let pillRadius: CGFloat = 10
    static let hairline: CGFloat = 0.5

    static func popoverSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.145, green: 0.148, blue: 0.168)
            : Color(red: 0.996, green: 0.992, blue: 0.984)
    }

    static func hairlineRim(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.15)
            : Color(red: 0.15, green: 0.14, blue: 0.12).opacity(0.13)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.15, green: 0.14, blue: 0.12).opacity(0.09)
    }

    static func delayColor(_ ms: Int) -> Color {
        if ms <= 0 { return secondary }
        if ms < 180 { return emerald }
        if ms < 400 { return amber }
        return crimson
    }
}

struct MehoHairline: View {
    var body: some View {
        Rectangle()
            .fill(MehoTheme.separator)
            .frame(height: MehoTheme.hairline)
    }
}

struct MehoSectionHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let trailing: Trailing

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(MehoTheme.secondary)
                .textCase(.uppercase)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(MehoTheme.secondary.opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.top, 9)
        .padding(.bottom, 2)
    }
}
