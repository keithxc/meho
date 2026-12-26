import SwiftUI
import UIKit

/// Nib-inspired eye button that temporarily reveals or re-hides sensitive network info
/// (IPs, domains, ports, URLs, UUIDs, and keys) across the workspace.
struct MehoPrivacyToggleButton: View {
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var compact = false

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if reduceMotion {
                privacy.toggleReveal()
            } else {
                withAnimation(.easeInOut(duration: 0.16)) {
                    privacy.toggleReveal()
                }
            }
        } label: {
            LucideIconView(icon: privacy.isMasked ? .eyeOff : .eye, size: compact ? 14 : 15)
                .foregroundStyle(privacy.isMasked ? MehoTheme.secondary : MehoTheme.accent)
                .frame(width: compact ? 28 : 30, height: compact ? 28 : 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(privacy.isMasked ? "Show sensitive info" : "Hide sensitive info")
        .accessibilityValue(privacy.isMasked ? "Hidden" : "Visible")
        .accessibilityIdentifier("mehoPrivacyToggle")
    }
}
