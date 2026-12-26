import SwiftUI

struct RulesSectionView: View {
    @ObservedObject var controller: VPNController

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MehoSectionHeader(
                "ROUTING & GEOIP",
                subtitle: controller.geoIPSize.map { "geoip.metadb · \(MehoFormat.bytes($0))" } ?? "geoip.metadb missing"
            ) {
                Button {
                    Task { await controller.downloadGeoDatabases() }
                } label: {
                    HStack(spacing: 4) {
                        if controller.isDownloadingGeo {
                            ProgressView().scaleEffect(0.65)
                        }
                        Text(controller.isDownloadingGeo ? "Updating…" : "Update GeoDB")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(MehoTheme.secondary)
                    }
                }
                .buttonStyle(.plain)
                .disabled(controller.isDownloadingGeo)
            }
            MehoHairline()

            // Country direct GeoIP row with Silex concentric anchored popover
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Country Direct Database")
                        .font(.system(size: 15))
                    Text(controller.ruleSwitches.countryMode.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                countryPicker
            }
            .frame(minHeight: 54)
            MehoHairline()

            // Flat hairline-separated built-in rule rows (2 columns on wide iPad, 1 on narrow)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 320), spacing: 28)],
                spacing: 0
            ) {
                ruleRow("Tailscale Private Net", "100.64/10 + MagicDNS → TAILNET", isOn: controller.ruleSwitches.tailnetSplit) { val in
                    var next = controller.ruleSwitches; next.tailnetSplit = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("LAN Direct", "192.168 / 10 / 172.16 / local", isOn: controller.ruleSwitches.lanDirect) { val in
                    var next = controller.ruleSwitches; next.lanDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Apple & iCloud Direct", "Keep updates and iCloud off VPS", isOn: controller.ruleSwitches.appleDirect) { val in
                    var next = controller.ruleSwitches; next.appleDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("China Apps Direct", "WeChat, XHS, Bilibili, Taobao, JD", isOn: controller.ruleSwitches.cnAppsDirect) { val in
                    var next = controller.ruleSwitches; next.cnAppsDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Overseas Fast Proxy", "Google, GitHub, X, AI → PROXY", isOn: controller.ruleSwitches.overseasFastProxy) { val in
                    var next = controller.ruleSwitches; next.overseasFastProxy = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Block Invalid Domains", "Reject .invalid, .example, single-label", isOn: controller.ruleSwitches.blockInvalidDomains) { val in
                    var next = controller.ruleSwitches; next.blockInvalidDomains = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Anti-DNS Leak", "Overseas DoH forced through #PROXY", isOn: controller.ruleSwitches.antiDNSLeak) { val in
                    var next = controller.ruleSwitches; next.antiDNSLeak = val
                    Task { await controller.applyRuleSwitches(next) }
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
            note: "Uses offline geoip.metadb ISO country codes; hot-reloads immediately.",
            options: options,
            selection: controller.ruleSwitches.countryMode,
            onSelect: { mode in
                var next = controller.ruleSwitches
                next.countryMode = mode
                if mode != .cn && next.cnAppsDirect {
                    next.cnAppsDirect = false
                } else if mode == .cn {
                    next.cnAppsDirect = true
                }
                Task { await controller.applyRuleSwitches(next) }
            }
        ) {
            HStack(spacing: 5) {
                Text(controller.ruleSwitches.countryMode.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(MehoTheme.accent)
                LucideIconView(icon: .chevronDown, size: 13)
                    .foregroundStyle(MehoTheme.accent)
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
    }

    private func ruleRow(_ title: String, _ detail: String, isOn: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14.5))
                        .foregroundStyle(MehoTheme.ink)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(get: { isOn }, set: { onChange($0) }))
                    .labelsHidden()
                    .tint(MehoTheme.accent)
            }
            .frame(minHeight: 52)
            MehoHairline()
        }
    }
}
