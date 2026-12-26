import SwiftUI

struct DashboardView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                bannersSection
                connectionHeroCard
                metricsGrid
                tailscaleStatusCard
                memoryBudgetCard
                if !controller.proxyGroups.isEmpty {
                    quickGroupsCard
                }
            }
            .padding(16)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .background(MehoTheme.canvasBackground(scheme).ignoresSafeArea())
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                modePicker
            }
        }
    }

    @ViewBuilder
    private var bannersSection: some View {
        if let err = controller.errorBanner {
            MehoCard {
                HStack(alignment: .top, spacing: 10) {
                    LucideIconView(icon: .alertTriangle, size: 18)
                        .foregroundStyle(MehoTheme.crimson)
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                    Spacer()
                    Button {
                        controller.errorBanner = nil
                    } label: {
                        LucideIconView(icon: .x, size: 15)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if let notice = controller.noticeBanner {
            MehoCard {
                HStack(spacing: 10) {
                    LucideIconView(icon: .check, size: 16)
                        .foregroundStyle(MehoTheme.emerald)
                    Text(notice)
                        .font(.system(size: 13))
                    Spacer()
                    Button {
                        controller.noticeBanner = nil
                    } label: {
                        LucideIconView(icon: .x, size: 15)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var connectionHeroCard: some View {
        MehoCard {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 10, height: 10)
                        Text(controller.statusLabel)
                            .font(.system(size: 20, weight: .semibold))
                    }
                    Text(subtitleLine)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 14) {
                        Toggle(isOn: Binding(
                            get: { controller.onDemandEnabled },
                            set: { val in Task { await controller.setOnDemand(val) } }
                        )) {
                            Text("On-Demand")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .toggleStyle(.switch)
                        .fixedSize()
                    }
                    .padding(.top, 4)
                }

                Spacer()

                Button {
                    Task { await controller.toggleConnection() }
                } label: {
                    ZStack {
                        Circle()
                            .fill(controller.isConnected ? MehoTheme.emerald : MehoTheme.accent)
                            .frame(width: 64, height: 64)
                        if controller.isTransitioning {
                            ProgressView()
                                .tint(.white)
                        } else {
                            LucideIconView(icon: .power, size: 26, strokeWidth: 2.0)
                                .foregroundStyle(.white)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(controller.isConnected ? "Disconnect VPN" : "Connect VPN")
            }
        }
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
            metricTile(
                title: "Download",
                value: MehoFormat.speed(controller.tunnelStatus.downSpeed),
                detail: "Total \(MehoFormat.bytes(controller.tunnelStatus.downTotal))",
                icon: .arrowDown,
                tint: MehoTheme.emerald
            )
            metricTile(
                title: "Upload",
                value: MehoFormat.speed(controller.tunnelStatus.upSpeed),
                detail: "Total \(MehoFormat.bytes(controller.tunnelStatus.upTotal))",
                icon: .arrowUp,
                tint: MehoTheme.accent
            )
            metricTile(
                title: "Connections",
                value: "\(controller.tunnelStatus.connectionsCount)",
                detail: controller.isConnected ? "Uptime \(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds))" : "Idle",
                icon: .activity,
                tint: MehoTheme.violet
            )
        }
    }

    private func metricTile(title: String, value: String, detail: String, icon: MehoIcon, tint: Color) -> some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    LucideIconView(icon: icon, size: 15)
                        .foregroundStyle(tint)
                }
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var tailscaleStatusCard: some View {
        let tsProxies = controller.tunnelStatus.tailscaleProxies ?? []
        return MehoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    LucideIconView(icon: .lock, size: 16)
                        .foregroundStyle(MehoTheme.violet)
                    Text("Tailscale / Headscale")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(tsProxies.isEmpty ? "Not configured" : tsProxies.joined(separator: ", "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tsProxies.isEmpty ? .secondary : MehoTheme.violet)
                }

                if let note = controller.tailscaleNote {
                    Text(note)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Runs embedded tsnet inside the single PacketTunnel alongside VLESS.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                if let authURLString = controller.tailscaleAuthURL, let url = URL(string: authURLString) {
                    Button {
                        openURL(url)
                    } label: {
                        HStack(spacing: 6) {
                            LucideIconView(icon: .externalLink, size: 14)
                            Text("Authorize Headscale / Tailscale Node")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(MehoTheme.violet.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(MehoTheme.violet)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var memoryBudgetCard: some View {
        let phys = controller.tunnelStatus.physFootprintBytes ?? 0
        let limit = controller.tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
        let ratio = min(Double(phys) / Double(max(limit, 1)), 1.0)
        let barColor: Color = ratio > 0.80 ? MehoTheme.crimson : (ratio > 0.65 ? MehoTheme.amber : MehoTheme.emerald)

        return MehoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    LucideIconView(icon: .cpu, size: 16)
                        .foregroundStyle(barColor)
                    Text("Extension Memory Budget")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button {
                        Task { await controller.triggerGC() }
                    } label: {
                        HStack(spacing: 4) {
                            LucideIconView(icon: .refreshCw, size: 13)
                            Text("GC")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.isConnected)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.18))
                        Capsule()
                            .fill(barColor)
                            .frame(width: max(geo.size.width * ratio, controller.isConnected ? 8 : 0))
                    }
                }
                .frame(height: 8)

                HStack {
                    Text("Jetsam footprint: \(MehoFormat.megabytes(phys)) / \(MehoFormat.megabytes(limit))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Go heap: \(MehoFormat.megabytes(controller.tunnelStatus.goMemoryBytes))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var quickGroupsCard: some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    LucideIconView(icon: .server, size: 16)
                        .foregroundStyle(MehoTheme.accent)
                    Text("Active Groups")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                }
                ForEach(controller.proxyGroups.prefix(4)) { group in
                    HStack {
                        Text(group.name)
                            .font(.system(size: 13.5, weight: .medium))
                        Spacer()
                        Text(group.now ?? "-")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var modePicker: some View {
        let options = RoutingMode.allCases.map { mode in
            MehoPopoverOption(
                value: mode,
                title: mode.title,
                subtitle: mode.subtitle,
                icon: mode == .rule ? .slidersHorizontal : (mode == .global ? .globe : .zap)
            )
        }
        return MehoAnchoredPicker(
            title: "Routing Mode",
            options: options,
            selection: controller.tunnelStatus.routingMode,
            onSelect: { mode in
                Task { await controller.setMode(mode) }
            }
        ) {
            HStack(spacing: 6) {
                LucideIconView(icon: .slidersHorizontal, size: 14)
                Text(controller.tunnelStatus.routingMode.title)
                    .font(.system(size: 13, weight: .semibold))
                LucideIconView(icon: .chevronDown, size: 13)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .disabled(!controller.isConnected)
    }

    private var statusColor: Color {
        switch controller.vpnStatus {
        case .connected: return MehoTheme.emerald
        case .connecting, .reasserting, .disconnecting: return MehoTheme.amber
        default: return Color.secondary.opacity(0.5)
        }
    }

    private var subtitleLine: String {
        if controller.isConnected {
            return "Mihomo \(controller.tunnelStatus.mihomoVersion) · \(controller.tunnelStatus.routingMode.title) mode · v\(MehoConstants.appVersion)"
        }
        return "Single-tunnel VLESS + Headscale · v\(MehoConstants.appVersion)"
    }
}
