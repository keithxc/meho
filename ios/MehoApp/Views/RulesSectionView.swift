import SwiftUI

struct RulesSectionView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.mehoMetrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MehoSectionHeader(
                "ROUTING & GEOIP",
                subtitle: geoSubtitle
            ) {
                Button {
                    Task { await controller.downloadGeoDatabases() }
                } label: {
                    Group {
                        if controller.isDownloadingGeo {
                            ProgressView().scaleEffect(0.68)
                        } else {
                            LucideIconView(icon: .download, size: 14)
                                .foregroundStyle(MehoTheme.secondary)
                        }
                    }
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(controller.isDownloadingGeo)
                .accessibilityLabel("Update Geo Databases")
            }
            MehoHairline()

            // Country direct GeoIP row with Silex concentric anchored popover
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0.5) {
                    Text(metrics.isCompactWidth ? "Country Direct" : "Country Direct Database")
                        .font(.system(size: 13.5))
                        .lineLimit(1)
                    Text(controller.ruleSwitches.countryMode.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                countryPicker
            }
            .padding(.vertical, 5)
            MehoHairline()

            // Flat hairline-separated built-in rule rows (2 columns on iPad/unfolded Duo, 1 on compact)
            let columns = metrics.usesTwoColumnRules
                ? [GridItem(.flexible(), spacing: 28), GridItem(.flexible(), spacing: 28)]
                : [GridItem(.flexible())]
            LazyVGrid(columns: columns, spacing: 0) {
                ruleRow("Tailscale Private Net", "100.64/10 + MagicDNS → TAILNET", isOn: controller.ruleSwitches.tailnetSplit) { val in
                    var next = controller.ruleSwitches; next.tailnetSplit = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("LAN Direct", "192.168 / 10 / 172.16 / local", isOn: controller.ruleSwitches.lanDirect) { val in
                    var next = controller.ruleSwitches; next.lanDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Apple & iCloud Direct", "GEOSITE apple/icloud + 17/8 (tv/news→PROXY)", isOn: controller.ruleSwitches.appleDirect) { val in
                    var next = controller.ruleSwitches; next.appleDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("China Apps Direct", "WeChat, XHS, Steam, GEOSITE,cn", isOn: controller.ruleSwitches.cnAppsDirect) { val in
                    var next = controller.ruleSwitches; next.cnAppsDirect = val
                    Task { await controller.applyRuleSwitches(next) }
                }
                ruleRow("Overseas Fast Proxy", "GitHub, Google, GFW, !cn → PROXY", isOn: controller.ruleSwitches.overseasFastProxy) { val in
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

    private var geoSubtitle: String {
        switch (controller.geoIPSize, controller.geoSiteSize) {
        case let (ip?, site?):
            let total = MehoFormat.bytes(ip + site)
            return metrics.isCompactWidth ? total : "geoip + geosite · \(total)"
        case let (ip?, nil):
            return metrics.isCompactWidth ? MehoFormat.bytes(ip) : "geoip · \(MehoFormat.bytes(ip)) (no geosite)"
        default:
            return metrics.isCompactWidth ? "Missing" : "geoip/geosite missing"
        }
    }

    private var countryPicker: some View {
        let mode = controller.ruleSwitches.countryMode
        let options = CountryDirectMode.allCases.map { item in
            MehoPopoverOption(
                value: item,
                title: item.title,
                subtitle: item.subtitle,
                icon: item == .none ? .zap : .globe
            )
        }
        return MehoAnchoredPicker(
            title: "Country Direct GeoIP",
            note: "Uses offline geoip.metadb ISO country codes; hot-reloads immediately.",
            options: options,
            selection: mode,
            onSelect: { picked in
                var next = controller.ruleSwitches
                next.countryMode = picked
                if picked != .cn && next.cnAppsDirect {
                    next.cnAppsDirect = false
                } else if picked == .cn {
                    next.cnAppsDirect = true
                }
                Task { await controller.applyRuleSwitches(next) }
            }
        ) {
            HStack(spacing: 3) {
                Text(metrics.isCompactWidth ? mode.shortLabel : mode.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(MehoTheme.accent)
                    .fixedSize()
                LucideIconView(icon: .chevronDown, size: 11.5)
                    .foregroundStyle(MehoTheme.accent)
            }
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
    }

    private func ruleRow(_ title: String, _ detail: String, isOn: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0.5) {
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundStyle(MehoTheme.ink)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Toggle("", isOn: Binding(get: { isOn }, set: { onChange($0) }))
                    .labelsHidden()
                    .tint(MehoTheme.accent)
                    .scaleEffect(0.80, anchor: .trailing)
            }
            .padding(.vertical, 3.5)
            MehoHairline()
        }
    }
}
