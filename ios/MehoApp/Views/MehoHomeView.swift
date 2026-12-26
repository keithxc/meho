import SwiftUI

/// Nib-inspired cardless single-screen flat workspace adapted across:
/// - iPad full-screen & iPadOS 26/27 non-fullscreen floating/tiled windows (traffic lights + drag bar)
/// - iPhone portrait & landscape
/// - iPhone Duo folded outer cover (top-corner hardware island clearance + full lower width)
///   and unfolded inner display (55pt R-corner clearance + 2-column workbench)
struct MehoHomeView: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.openURL) private var openURL

    @State private var metrics: MehoViewportMetrics = .default
    @State private var editingVLESS: EditableVLESSNode?
    @State private var showAddVLESS = false
    @State private var showTailscaleEditor = false

    var body: some View {
        VStack(spacing: 0) {
            pinnedTopBar
            MehoHairline()
                .padding(.leading, metrics.reclaimsDuoOuterLowerWidth ? metrics.topCornerLeftInset : 0)
                .padding(.trailing, metrics.reclaimsDuoOuterLowerWidth ? metrics.topCornerRightInset : 0)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    bannersSection
                        .padding(.leading, metrics.heroLeadingInset)
                        .padding(.trailing, metrics.heroTrailingInset)

                    heroSection
                        .padding(.leading, metrics.heroLeadingInset)
                        .padding(.trailing, metrics.heroTrailingInset)

                    VStack(alignment: .leading, spacing: 0) {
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
                    .padding(.horizontal, metrics.bodyHorizontalInset)
                }
                .padding(.bottom, 36)
                .frame(maxWidth: 880)
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea(.container, edges: metrics.reclaimsDuoOuterLowerWidth ? .horizontal : [])
        .background(
            ZStack {
                MehoTheme.background
                MehoWindowMetricsReader { next in
                    if metrics != next { metrics = next }
                }
            }
            .ignoresSafeArea()
        )
        .environment(\.mehoMetrics, metrics)
        .foregroundStyle(MehoTheme.ink)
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

    /// Pinned header bar stays clear of iPadOS 26/27 top-left traffic lights,
    /// Duo outer top-right camera/clock island, and Duo unfolded 55pt top R-corners.
    private var pinnedTopBar: some View {
        ZStack {
            MehoWindowDragArea()

            HStack(spacing: metrics.isTightHeader ? 8 : 12) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text("Meho")
                        .font(.system(size: 17, weight: .semibold))
                        .fixedSize()
                    if !metrics.isTightHeader {
                        Text(controller.tunnelStatus.mihomoVersion)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: metrics.isTightHeader ? 4 : 8) {
                    modePicker
                    MehoPrivacyToggleButton(compact: metrics.isTightHeader)

                    Button {
                        Task {
                            await controller.refreshAllLiveState()
                            await controller.testAllNodes()
                        }
                    } label: {
                        LucideIconView(icon: .refreshCw, size: metrics.isTightHeader ? 15 : 16)
                            .foregroundStyle(controller.isConnected ? MehoTheme.ink : MehoTheme.secondary.opacity(0.45))
                            .frame(width: metrics.isTightHeader ? 32 : 36, height: metrics.isTightHeader ? 32 : 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.isConnected)
                    .accessibilityLabel("Refresh & Ping All")
                }
            }
            .padding(.leading, metrics.headerLeadingInset)
            .padding(.trailing, metrics.headerTrailingInset)
            .frame(maxWidth: metrics.hasWindowControls ? .infinity : 880)
            .frame(maxWidth: .infinity)
        }
        .frame(height: metrics.headerContentHeight)
        .padding(.top, metrics.headerTopPad)
        .padding(.bottom, metrics.headerBottomPad)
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
            .padding(.vertical, 10)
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
            .padding(.vertical, 9)
            MehoHairline()
        }

        if let authURL = controller.tailscaleAuthURL, let url = URL(string: authURL) {
            HStack(spacing: 10) {
                LucideIconView(icon: .lock, size: 15).foregroundStyle(MehoTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tailscale Authorization")
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Text(privacy.url(authURL))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button { openURL(url) } label: {
                    LucideIconView(icon: .externalLink, size: 15)
                        .foregroundStyle(MehoTheme.accent)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Tailscale Authorization URL")
            }
            .padding(.vertical, 10)
            MehoHairline()
        }
    }

    private var heroSection: some View {
        let phys = controller.tunnelStatus.physFootprintBytes ?? 0
        let limit = controller.tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
        let ratio = min(Double(phys) / Double(max(limit, 1)), 1.0)
        let memColor: Color = ratio > 0.80 ? MehoTheme.crimson : (ratio > 0.65 ? MehoTheme.amber : MehoTheme.accent)

        return VStack(alignment: .leading, spacing: metrics.isCompactWidth ? 14 : 18) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.statusLabel)
                        .font(.system(size: metrics.isCompactWidth ? 23 : 28, weight: .light))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    heroStatusMeta
                }

                Spacer(minLength: 8)

                HStack(spacing: metrics.isCompactWidth ? 8 : 14) {
                    // Icon-led Auto On-Demand toggle (Lucide infinity) avoids text wrap on narrow viewports
                    Button {
                        Task { await controller.setOnDemand(!controller.onDemandEnabled) }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            LucideIconView(icon: .infinity, size: 16, strokeWidth: 1.85)
                                .foregroundStyle(controller.onDemandEnabled ? MehoTheme.accent : MehoTheme.secondary)
                                .frame(width: 36, height: 36)
                            if controller.onDemandEnabled {
                                Circle()
                                    .fill(MehoTheme.accent)
                                    .frame(width: 5, height: 5)
                                    .offset(x: -5, y: 6)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Auto Reconnect")
                    .accessibilityValue(controller.onDemandEnabled ? "On" : "Off")

                    Button {
                        Task { await controller.toggleConnection() }
                    } label: {
                        HStack(spacing: 6) {
                            if controller.isTransitioning {
                                ProgressView()
                                    .scaleEffect(0.75)
                                    .tint(controller.isConnected ? MehoTheme.ink : Color.white)
                            } else {
                                LucideIconView(icon: .power, size: 15, strokeWidth: 2.0)
                            }
                            if !metrics.isCompactWidth {
                                Text(controller.isConnected ? "Disconnect" : "Connect")
                                    .font(.system(size: 14, weight: .medium))
                                    .fixedSize()
                            }
                        }
                        .padding(.horizontal, metrics.isCompactWidth ? 14 : 16)
                        .frame(height: 36)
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
                    icon: .arrowDown,
                    label: metrics.isUltraCompact ? nil : "DOWN",
                    value: MehoFormat.speed(controller.tunnelStatus.downSpeed),
                    detail: metrics.isCompactWidth
                        ? MehoFormat.bytes(controller.tunnelStatus.downTotal)
                        : "Total \(MehoFormat.bytes(controller.tunnelStatus.downTotal))"
                )
                verticalRule
                telemetryColumn(
                    icon: .arrowUp,
                    label: metrics.isUltraCompact ? nil : "UP",
                    value: MehoFormat.speed(controller.tunnelStatus.upSpeed),
                    detail: metrics.isCompactWidth
                        ? MehoFormat.bytes(controller.tunnelStatus.upTotal)
                        : "Total \(MehoFormat.bytes(controller.tunnelStatus.upTotal))"
                )
                .padding(.leading, metrics.isCompactWidth ? 10 : 16)
                verticalRule
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        LucideIconView(icon: .cpu, size: 11.5, strokeWidth: 1.8)
                            .foregroundStyle(MehoTheme.secondary)
                        if !metrics.isUltraCompact {
                            Text(metrics.isCompactWidth ? "MEM" : "MEMORY")
                                .font(.system(size: 10.5, weight: .semibold))
                                .tracking(0.4)
                                .foregroundStyle(MehoTheme.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        Button {
                            Task { await controller.triggerGC() }
                        } label: {
                            LucideIconView(icon: .sparkles, size: 12.5, strokeWidth: 1.8)
                                .foregroundStyle(controller.isConnected ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                                .frame(width: 24, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                        .accessibilityLabel("Run Go Garbage Collection")
                    }
                    Text(MehoFormat.megabytes(phys))
                        .font(.system(size: metrics.isCompactWidth ? 15 : 17, weight: .light, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(MehoTheme.separator)
                            Rectangle()
                                .fill(memColor)
                                .frame(width: max(geo.size.width * ratio, controller.isConnected ? 4 : 0))
                        }
                    }
                    .frame(height: 3)
                    Text(metrics.isCompactWidth ? "/ 50 MB" : "of 50 MB Jetsam limit")
                        .font(.system(size: 11))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                .padding(.leading, metrics.isCompactWidth ? 10 : 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, metrics.isCompactWidth ? 16 : 20)
    }

    private var heroStatusMeta: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3.5) {
                LucideIconView(icon: .globe, size: 11.5, strokeWidth: 1.8)
                Text(metrics.isCompactWidth
                     ? controller.ruleSwitches.countryMode.rawValue.uppercased()
                     : controller.ruleSwitches.countryMode.shortLabel)
                    .lineLimit(1)
            }
            if controller.isConnected {
                HStack(spacing: 3.5) {
                    LucideIconView(icon: .clock, size: 11.5, strokeWidth: 1.8)
                    Text(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds))
                        .monospacedDigit()
                        .lineLimit(1)
                }
                HStack(spacing: 3) {
                    LucideIconView(icon: .arrowUpDown, size: 11.5, strokeWidth: 1.8)
                    Text("\(controller.tunnelStatus.connectionsCount)")
                        .monospacedDigit()
                        .lineLimit(1)
                }
            } else {
                Text("VLESS + Tailnet")
                    .lineLimit(1)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(MehoTheme.secondary)
    }

    private func telemetryColumn(icon: MehoIcon, label: String?, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                LucideIconView(icon: icon, size: 11.5, strokeWidth: 1.8)
                    .foregroundStyle(MehoTheme.secondary)
                if let label {
                    Text(label)
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
            }
            Text(value)
                .font(.system(size: metrics.isCompactWidth ? 15 : 17, weight: .light, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, metrics.isCompactWidth ? 8 : 12)
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(MehoTheme.separator)
            .frame(width: MehoTheme.hairline, height: 46)
    }

    private var modePicker: some View {
        let mode = controller.tunnelStatus.routingMode
        let modeIcon: MehoIcon = mode == .rule ? .slidersHorizontal : (mode == .global ? .globe : .zap)
        let options = RoutingMode.allCases.map { item in
            MehoPopoverOption(
                value: item,
                title: item.title,
                subtitle: item.subtitle,
                icon: item == .rule ? .slidersHorizontal : (item == .global ? .globe : .zap)
            )
        }
        return MehoAnchoredPicker(
            title: "Routing Mode",
            options: options,
            selection: mode,
            onSelect: { picked in Task { await controller.setMode(picked) } }
        ) {
            HStack(spacing: 4) {
                LucideIconView(icon: modeIcon, size: 14, strokeWidth: 1.85)
                    .foregroundStyle(controller.isConnected ? MehoTheme.ink : MehoTheme.secondary)
                if !metrics.isUltraCompact {
                    Text(mode.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .fixedSize()
                }
                LucideIconView(icon: .chevronDown, size: 11.5)
                    .foregroundStyle(MehoTheme.secondary)
            }
            .frame(minHeight: 34)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .disabled(!controller.isConnected)
        .accessibilityLabel("Routing Mode: \(mode.title)")
    }

    private var statusColor: Color {
        switch controller.vpnStatus {
        case .connected: return MehoTheme.accent
        case .connecting, .reasserting, .disconnecting: return MehoTheme.amber
        default: return MehoTheme.ink.opacity(0.25)
        }
    }
}
