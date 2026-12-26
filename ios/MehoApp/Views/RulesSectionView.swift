import SwiftUI

struct RulesSectionView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    LucideIconView(icon: .slidersHorizontal, size: 16).foregroundStyle(MehoTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Split Rules & Country GeoIP")
                            .font(.system(size: 14.5, weight: .semibold))
                        Text("One-tap switches update config.yaml and hot-reload Mihomo without editing YAML.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // Country direct GeoIP database selector row
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Country Direct Database")
                            .font(.system(size: 13, weight: .semibold))
                        HStack(spacing: 6) {
                            Circle()
                                .fill(controller.geoIPSize != nil ? MehoTheme.emerald : MehoTheme.amber)
                                .frame(width: 7, height: 7)
                            Text(controller.geoIPSize != nil
                                 ? "geoip.metadb (\(MehoFormat.bytes(controller.geoIPSize!)))"
                                 : "geoip.metadb missing")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    countryPicker

                    Button {
                        Task { await controller.downloadGeoDatabases() }
                    } label: {
                        HStack(spacing: 4) {
                            if controller.isDownloadingGeo {
                                ProgressView().scaleEffect(0.7)
                            } else {
                                LucideIconView(icon: .download, size: 13)
                            }
                            Text("GeoDB").font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.isDownloadingGeo)
                }
                .padding(11)
                .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous))

                // Flat grid of built-in rule toggle pills
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 9)], spacing: 9) {
                    rulePill(
                        title: "Tailscale Private Net",
                        detail: "100.64/10 + MagicDNS -> TAILNET",
                        isOn: controller.ruleSwitches.tailnetSplit
                    ) { val in
                        var next = controller.ruleSwitches; next.tailnetSplit = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "LAN Direct",
                        detail: "192.168 / 10 / 172.16 / local",
                        isOn: controller.ruleSwitches.lanDirect
                    ) { val in
                        var next = controller.ruleSwitches; next.lanDirect = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "Apple & iCloud Direct",
                        detail: "Avoid routing updates via VPS",
                        isOn: controller.ruleSwitches.appleDirect
                    ) { val in
                        var next = controller.ruleSwitches; next.appleDirect = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "China Apps Direct",
                        detail: "WeChat, XHS, Bilibili, Taobao, JD",
                        isOn: controller.ruleSwitches.cnAppsDirect
                    ) { val in
                        var next = controller.ruleSwitches; next.cnAppsDirect = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "Overseas Fast Proxy",
                        detail: "Google, GitHub, X, AI -> PROXY",
                        isOn: controller.ruleSwitches.overseasFastProxy
                    ) { val in
                        var next = controller.ruleSwitches; next.overseasFastProxy = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "Block Invalid / Stray",
                        detail: "Reject .invalid, .example, single-label",
                        isOn: controller.ruleSwitches.blockInvalidDomains
                    ) { val in
                        var next = controller.ruleSwitches; next.blockInvalidDomains = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                    rulePill(
                        title: "Anti-DNS Leak",
                        detail: "Overseas DoH forced via #PROXY",
                        isOn: controller.ruleSwitches.antiDNSLeak
                    ) { val in
                        var next = controller.ruleSwitches; next.antiDNSLeak = val
                        Task { await controller.applyRuleSwitches(next) }
                    }
                }
            }
        }
    }

    private var countryPicker: some View {
        let options = CountryDirectMode.allCases.map { mode in
            MehoPopoverOption(
                value: mode,
                title: mode.title,
                subtitle: mode.subtitle,
                icon: mode == .none ? .zap : .globe
            )
        }
        return MehoAnchoredPicker(
            title: "Country Direct GeoIP",
            note: "Uses offline geoip.metadb ISO codes; changes take effect immediately.",
            options: options,
            selection: controller.ruleSwitches.countryMode,
            onSelect: { mode in
                var next = controller.ruleSwitches
                next.countryMode = mode
                if mode != .cn && next.cnAppsDirect {
                    // Auto-relax China-specific direct apps when switching to another country mode.
                    next.cnAppsDirect = false
                } else if mode == .cn {
                    next.cnAppsDirect = true
                }
                Task { await controller.applyRuleSwitches(next) }
            }
        ) {
            HStack(spacing: 6) {
                LucideIconView(icon: .globe, size: 13)
                Text(controller.ruleSwitches.countryMode.shortLabel)
                    .font(.system(size: 12.5, weight: .semibold))
                LucideIconView(icon: .chevronDown, size: 12)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(MehoTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .foregroundStyle(MehoTheme.accent)
        }
    }

    private func rulePill(title: String, detail: String, isOn: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        Button {
            onChange(!isOn)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                ZStack {
                    Capsule()
                        .fill(isOn ? MehoTheme.emerald : Color.secondary.opacity(0.24))
                        .frame(width: 36, height: 21)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 17, height: 17)
                        .offset(x: isOn ? 7.5 : -7.5)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                    .fill(isOn ? MehoTheme.emerald.opacity(scheme == .dark ? 0.14 : 0.08) : Color.secondary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                    .strokeBorder(isOn ? MehoTheme.emerald.opacity(0.45) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
