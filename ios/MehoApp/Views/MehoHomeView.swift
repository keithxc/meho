import SwiftUI

/// Nib-inspired cardless single-screen flat workspace:
/// Continuous paper/obsidian canvas, 0.5pt hairline rules, crisp monospace numerals,
/// zero card boxes, zero multi-tab page switching.
struct MehoHomeView: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.openURL) private var openURL

    @State private var editingVLESS: EditableVLESSNode?
    @State private var showAddVLESS = false
    @State private var showTailscaleEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topBar
                MehoHairline()

                bannersSection
                heroSection
                MehoHairline()

                NodesSectionView(
                    controller: controller,
                    onAddVLESS: { showAddVLESS = true },
                    onEditVLESS: { editingVLESS = $0 },
                    onEditTailscale: { showTailscaleEditor = true }
                )

                RulesSectionView(controller: controller)
                InlineLogsConfigView(controller: controller)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
        }
        .background(MehoTheme.background.ignoresSafeArea())
        .foregroundStyle(MehoTheme.ink)
        .toolbar(.hidden, for: .navigationBar)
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

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text("Meho")
                    .font(.system(size: 18, weight: .semibold))
                Text(controller.tunnelStatus.mihomoVersion)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(MehoTheme.secondary)
            }

            Spacer()

            modePicker

            MehoPrivacyToggleButton()

            Button {
                Task {
                    await controller.refreshAllLiveState()
                    await controller.testAllNodes()
                }
            } label: {
                LucideIconView(icon: .refreshCw, size: 16)
                    .foregroundStyle(controller.isConnected ? MehoTheme.ink : MehoTheme.secondary.opacity(0.45))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!controller.isConnected)
        }
        .frame(height: 52)
    }

    @ViewBuilder
    private var bannersSection: some View {
        if let err = controller.errorBanner {
            HStack(alignment: .top, spacing: 10) {
                LucideIconView(icon: .alertTriangle, size: 15)
                    .foregroundStyle(MehoTheme.crimson)
                    .padding(.top, 2)
                Text(privacy.text(err))
                    .font(.system(size: 13))
                    .foregroundStyle(MehoTheme.crimson)
                Spacer()
                Button { controller.errorBanner = nil } label: {
                    LucideIconView(icon: .x, size: 14).foregroundStyle(MehoTheme.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 12)
            MehoHairline()
        }

        if let notice = controller.noticeBanner {
            HStack(spacing: 10) {
                Circle().fill(MehoTheme.accent).frame(width: 6, height: 6)
                Text(privacy.text(notice))
                    .font(.system(size: 13))
                    .foregroundStyle(MehoTheme.secondary)
                Spacer()
                Button { controller.noticeBanner = nil } label: {
                    LucideIconView(icon: .x, size: 14).foregroundStyle(MehoTheme.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 10)
            MehoHairline()
        }

        if let authURL = controller.tailscaleAuthURL, let url = URL(string: authURL) {
            HStack(spacing: 12) {
                LucideIconView(icon: .lock, size: 15).foregroundStyle(MehoTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tailscale / Headscale Authorization Required")
                        .font(.system(size: 13, weight: .medium))
                    Text(privacy.url(authURL))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("Open") { openURL(url) }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MehoTheme.accent)
                    .buttonStyle(.plain)
            }
            .padding(.vertical, 12)
            MehoHairline()
        }
    }

    private var heroSection: some View {
        let phys = controller.tunnelStatus.physFootprintBytes ?? 0
        let limit = controller.tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
        let ratio = min(Double(phys) / Double(max(limit, 1)), 1.0)
        let memColor: Color = ratio > 0.80 ? MehoTheme.crimson : (ratio > 0.65 ? MehoTheme.amber : MehoTheme.accent)

        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.statusLabel)
                        .font(.system(size: 28, weight: .light))
                    Text(heroSubtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MehoTheme.secondary)
                }

                Spacer()

                HStack(spacing: 16) {
                    Button {
                        Task { await controller.setOnDemand(!controller.onDemandEnabled) }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(controller.onDemandEnabled ? MehoTheme.accent : MehoTheme.ink.opacity(0.22))
                                .frame(width: 6, height: 6)
                            Text("Auto")
                                .font(.system(size: 13, weight: controller.onDemandEnabled ? .medium : .regular))
                                .foregroundStyle(controller.onDemandEnabled ? MehoTheme.ink : MehoTheme.secondary)
                        }
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await controller.toggleConnection() }
                    } label: {
                        HStack(spacing: 7) {
                            if controller.isTransitioning {
                                ProgressView()
                                    .scaleEffect(0.75)
                                    .tint(controller.isConnected ? MehoTheme.ink : Color.white)
                            } else {
                                LucideIconView(icon: .power, size: 15, strokeWidth: 2.0)
                            }
                            Text(controller.isConnected ? "Disconnect" : "Connect")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(
                            Capsule()
                                .fill(controller.isConnected ? MehoTheme.subtleFill : MehoTheme.accent)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(controller.isConnected ? MehoTheme.separator : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(controller.isConnected ? MehoTheme.ink : Color.white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(controller.isConnected ? "Disconnect VPN" : "Connect VPN")
                }
            }

            // Quiet 3-column typographic telemetry strip separated only by vertical hairlines
            HStack(spacing: 0) {
                telemetryColumn(
                    label: "DOWN",
                    value: MehoFormat.speed(controller.tunnelStatus.downSpeed),
                    detail: "Total \(MehoFormat.bytes(controller.tunnelStatus.downTotal))"
                )
                verticalRule
                telemetryColumn(
                    label: "UP",
                    value: MehoFormat.speed(controller.tunnelStatus.upSpeed),
                    detail: "Total \(MehoFormat.bytes(controller.tunnelStatus.upTotal))"
                )
                .padding(.leading, 16)
                verticalRule
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("MEMORY")
                            .font(.system(size: 10.5, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(MehoTheme.secondary)
                        Spacer()
                        Button("GC") {
                            Task { await controller.triggerGC() }
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(controller.isConnected ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                    }
                    Text("\(MehoFormat.megabytes(phys))")
                        .font(.system(size: 17, weight: .light, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(MehoTheme.separator)
                            Rectangle()
                                .fill(memColor)
                                .frame(width: max(geo.size.width * ratio, controller.isConnected ? 4 : 0))
                        }
                    }
                    .frame(height: 3)
                    Text("of 50 MB Jetsam limit")
                        .font(.system(size: 11))
                        .foregroundStyle(MehoTheme.secondary)
                }
                .padding(.leading, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 20)
    }

    private func telemetryColumn(label: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(MehoTheme.secondary)
            Text(value)
                .font(.system(size: 17, weight: .light, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 12)
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(MehoTheme.separator)
            .frame(width: MehoTheme.hairline, height: 48)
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
                Text(controller.tunnelStatus.routingMode.title)
                    .font(.system(size: 14, weight: .medium))
                LucideIconView(icon: .chevronDown, size: 13)
                    .foregroundStyle(MehoTheme.secondary)
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .disabled(!controller.isConnected)
    }

    private var heroSubtitle: String {
        if controller.isConnected {
            return "\(controller.ruleSwitches.countryMode.shortLabel) · \(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds)) · \(controller.tunnelStatus.connectionsCount) connections"
        }
        return "\(controller.ruleSwitches.countryMode.shortLabel) · VLESS + Headscale single tunnel"
    }

    private var statusColor: Color {
        switch controller.vpnStatus {
        case .connected: return MehoTheme.accent
        case .connecting, .reasserting, .disconnecting: return MehoTheme.amber
        default: return MehoTheme.ink.opacity(0.25)
        }
    }
}
