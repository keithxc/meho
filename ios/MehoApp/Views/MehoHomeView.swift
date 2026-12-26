import SwiftUI

/// Single-screen flat workspace: connection, telemetry, nodes, rules, country GeoIP, logs, and config
/// laid out directly on one clean scrollable canvas without sidebar or multi-tab page switching.
struct MehoHomeView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    @State private var editingVLESS: EditableVLESSNode?
    @State private var showAddVLESS = false
    @State private var showTailscaleEditor = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                bannersSection
                heroConnectionCard
                NodesSectionView(
                    controller: controller,
                    onAddVLESS: { showAddVLESS = true },
                    onEditVLESS: { editingVLESS = $0 },
                    onEditTailscale: { showTailscaleEditor = true }
                )
                RulesSectionView(controller: controller)
                InlineLogsConfigView(controller: controller)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 1080)
            .frame(maxWidth: .infinity)
        }
        .background(MehoTheme.canvasBackground(scheme).ignoresSafeArea())
        .navigationTitle("Meho")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                modePicker
                Button {
                    Task {
                        await controller.refreshAllLiveState()
                        await controller.testAllNodes()
                    }
                } label: {
                    LucideIconView(icon: .refreshCw, size: 15)
                }
                .disabled(!controller.isConnected)
            }
        }
        .sheet(isPresented: $showAddVLESS) {
            VLESSEditorSheet(controller: controller, existing: nil)
        }
        .sheet(item: $editingVLESS) { node in
            VLESSEditorSheet(controller: controller, existing: node)
        }
        .sheet(isPresented: $showTailscaleEditor) {
            TailscaleEditorSheet(
                controller: controller,
                initial: controller.editableTailscaleNode ?? EditableTailscaleNode()
            )
        }
    }

    @ViewBuilder
    private var bannersSection: some View {
        if let err = controller.errorBanner {
            MehoCard {
                HStack(alignment: .top, spacing: 10) {
                    LucideIconView(icon: .alertTriangle, size: 17)
                        .foregroundStyle(MehoTheme.crimson)
                    Text(err).font(.system(size: 13))
                    Spacer()
                    Button { controller.errorBanner = nil } label: {
                        LucideIconView(icon: .x, size: 14).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if let notice = controller.noticeBanner {
            MehoCard {
                HStack(spacing: 10) {
                    LucideIconView(icon: .check, size: 15).foregroundStyle(MehoTheme.emerald)
                    Text(notice).font(.system(size: 13))
                    Spacer()
                    Button { controller.noticeBanner = nil } label: {
                        LucideIconView(icon: .x, size: 14).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if let authURL = controller.tailscaleAuthURL, let url = URL(string: authURL) {
            MehoCard {
                HStack(spacing: 10) {
                    LucideIconView(icon: .lock, size: 16).foregroundStyle(MehoTheme.violet)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tailscale / Headscale Authorization Needed")
                            .font(.system(size: 13, weight: .semibold))
                        Text(authURL)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Open") { openURL(url) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
        }
    }

    private var heroConnectionCard: some View {
        let phys = controller.tunnelStatus.physFootprintBytes ?? 0
        let limit = controller.tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
        let ratio = min(Double(phys) / Double(max(limit, 1)), 1.0)
        let memColor: Color = ratio > 0.80 ? MehoTheme.crimson : (ratio > 0.65 ? MehoTheme.amber : MehoTheme.emerald)

        return MehoCard {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Button {
                        Task { await controller.toggleConnection() }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(controller.isConnected ? MehoTheme.emerald : MehoTheme.accent)
                                .frame(width: 56, height: 56)
                            if controller.isTransitioning {
                                ProgressView().tint(.white)
                            } else {
                                LucideIconView(icon: .power, size: 24, strokeWidth: 2.0)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(controller.isConnected ? "Disconnect VPN" : "Connect VPN")

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(controller.statusLabel)
                                .font(.system(size: 18, weight: .semibold))
                            Text(controller.ruleSwitches.countryMode.shortLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(MehoTheme.accent.opacity(0.14), in: Capsule())
                                .foregroundStyle(MehoTheme.accent)
                        }
                        Text(controller.isConnected
                             ? "Mihomo \(controller.tunnelStatus.mihomoVersion) · Uptime \(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds)) · \(controller.tunnelStatus.connectionsCount) conns"
                             : "Single-tunnel VLESS + Headscale · v\(MehoConstants.appVersion)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle(isOn: Binding(
                        get: { controller.onDemandEnabled },
                        set: { val in Task { await controller.setOnDemand(val) } }
                    )) {
                        Text("Auto")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .toggleStyle(.switch)
                    .fixedSize()
                }

                // Compact 3-column live telemetry & 50 MB Jetsam memory strip
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    compactStat(
                        label: "Down",
                        value: MehoFormat.speed(controller.tunnelStatus.downSpeed),
                        sub: MehoFormat.bytes(controller.tunnelStatus.downTotal),
                        icon: .arrowDown,
                        tint: MehoTheme.emerald
                    )
                    compactStat(
                        label: "Up",
                        value: MehoFormat.speed(controller.tunnelStatus.upSpeed),
                        sub: MehoFormat.bytes(controller.tunnelStatus.upTotal),
                        icon: .arrowUp,
                        tint: MehoTheme.accent
                    )
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                LucideIconView(icon: .cpu, size: 13).foregroundStyle(memColor)
                                Text("RAM \(MehoFormat.megabytes(phys)) / 50 MB")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.secondary.opacity(0.18))
                                    Capsule()
                                        .fill(memColor)
                                        .frame(width: max(geo.size.width * ratio, controller.isConnected ? 6 : 0))
                                }
                            }
                            .frame(height: 6)
                            Text("Extension Jetsam footprint")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Button {
                            Task { await controller.triggerGC() }
                        } label: {
                            Text("GC")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                    }
                    .padding(10)
                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
        }
    }

    private func compactStat(label: String, value: String, sub: String, icon: MehoIcon, tint: Color) -> some View {
        HStack(spacing: 10) {
            LucideIconView(icon: icon, size: 15)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("\(label) · \(sub)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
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
            onSelect: { mode in Task { await controller.setMode(mode) } }
        ) {
            HStack(spacing: 5) {
                LucideIconView(icon: .slidersHorizontal, size: 13)
                Text(controller.tunnelStatus.routingMode.title)
                    .font(.system(size: 12.5, weight: .semibold))
                LucideIconView(icon: .chevronDown, size: 12)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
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
}
