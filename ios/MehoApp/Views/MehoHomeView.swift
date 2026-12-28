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
                .padding(.bottom, 18)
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

            HStack(spacing: metrics.isTightHeader ? 6 : 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6.5, height: 6.5)
                    Text("Meho")
                        .font(.system(size: 15.5, weight: .semibold))
                        .fixedSize()
                    if !metrics.isTightHeader {
                        Text(controller.tunnelStatus.mihomoVersion)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: metrics.isTightHeader ? 3 : 6) {
                    modePicker
                    MehoPrivacyToggleButton(compact: metrics.isTightHeader)

                    Button {
                        Task {
                            await controller.refreshAllLiveState()
                            await controller.testAllNodes()
                        }
                    } label: {
                        LucideIconView(icon: .refreshCw, size: metrics.isTightHeader ? 14 : 15)
                            .foregroundStyle(controller.isConnected ? MehoTheme.ink : MehoTheme.secondary.opacity(0.45))
                            .frame(width: metrics.isTightHeader ? 28 : 30, height: metrics.isTightHeader ? 28 : 30)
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
            .padding(.vertical, 6)
            MehoHairline()
        }

        if let notice = controller.noticeBanner {
            HStack(spacing: 8) {
                Circle().fill(MehoTheme.accent).frame(width: 5.5, height: 5.5)
                Text(privacy.text(notice))
                    .font(.system(size: 12))
                    .foregroundStyle(MehoTheme.secondary)
                Spacer()
                Button { controller.noticeBanner = nil } label: {
                    LucideIconView(icon: .x, size: 13).foregroundStyle(MehoTheme.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 6)
            MehoHairline()
        }

        if let authURL = controller.tailscaleAuthURL, let url = URL(string: authURL) {
            HStack(spacing: 8) {
                LucideIconView(icon: .lock, size: 14).foregroundStyle(MehoTheme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Tailscale Authorization")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Text(privacy.url(authURL))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button { openURL(url) } label: {
                    LucideIconView(icon: .externalLink, size: 14)
                        .foregroundStyle(MehoTheme.accent)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Tailscale Authorization URL")
            }
            .padding(.vertical, 6)
            MehoHairline()
        }
    }

    private var heroSection: some View {
        let phys = controller.tunnelStatus.physFootprintBytes ?? 0
        let limit = controller.tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
        let ratio = min(Double(phys) / Double(max(limit, 1)), 1.0)
        let memColor: Color = ratio > 0.80 ? MehoTheme.crimson : (ratio > 0.65 ? MehoTheme.amber : MehoTheme.accent)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(controller.statusLabel)
                        .font(.system(size: metrics.isCompactWidth ? 20 : 22, weight: .light))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    heroStatusMeta
                }

                Spacer(minLength: 6)

                HStack(spacing: 8) {
                    // Icon-led Auto On-Demand toggle (Lucide infinity)
                    Button {
                        Task { await controller.setOnDemand(!controller.onDemandEnabled) }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            LucideIconView(icon: .infinity, size: 15, strokeWidth: 1.85)
                                .foregroundStyle(controller.onDemandEnabled ? MehoTheme.accent : MehoTheme.secondary)
                                .frame(width: 32, height: 32)
                            if controller.onDemandEnabled {
                                Circle()
                                    .fill(MehoTheme.accent)
                                    .frame(width: 4.5, height: 4.5)
                                    .offset(x: -4, y: 5)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Auto Reconnect")
                    .accessibilityValue(controller.onDemandEnabled ? "On" : "Off")

                    planeGlassSwitch(
                        label: "Proxy",
                        icon: .globe,
                        isOn: controller.isProxyActive,
                        isLoading: controller.isTransitioning && controller.planeState.proxyEnabled
                    ) {
                        Task { await controller.toggleProxyPlane() }
                    }

                    planeGlassSwitch(
                        label: "Tailnet",
                        icon: .network,
                        isOn: controller.isTailnetActive,
                        isLoading: controller.isTransitioning && controller.planeState.tailnetEnabled
                    ) {
                        Task { await controller.toggleTailnetPlane() }
                    }
                }
            }

            // Tight Japanese-style 3-column typographic telemetry strip
            HStack(alignment: .center, spacing: 0) {
                telemetryColumn(
                    icon: .arrowDown,
                    accessibilityLabel: "Download",
                    value: MehoFormat.speed(controller.tunnelStatus.downSpeed),
                    detail: metrics.isCompactWidth
                        ? MehoFormat.bytes(controller.tunnelStatus.downTotal)
                        : "Total \(MehoFormat.bytes(controller.tunnelStatus.downTotal))"
                )
                verticalRule
                telemetryColumn(
                    icon: .arrowUp,
                    accessibilityLabel: "Upload",
                    value: MehoFormat.speed(controller.tunnelStatus.upSpeed),
                    detail: metrics.isCompactWidth
                        ? MehoFormat.bytes(controller.tunnelStatus.upTotal)
                        : "Total \(MehoFormat.bytes(controller.tunnelStatus.upTotal))"
                )
                .padding(.leading, metrics.isCompactWidth ? 9 : 14)
                verticalRule
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        LucideIconView(icon: .cpu, size: 11.5, strokeWidth: 1.8)
                            .foregroundStyle(MehoTheme.secondary)
                            .accessibilityLabel("Memory")
                        Spacer(minLength: 2)
                        Button {
                            Task { await controller.triggerGC() }
                        } label: {
                            LucideIconView(icon: .sparkles, size: 11.5, strokeWidth: 1.8)
                                .foregroundStyle(controller.isConnected ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                                .frame(width: 22, height: 14)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                        .accessibilityLabel("Run Go Garbage Collection")
                    }
                    .frame(height: 13)
                    Text(MehoFormat.megabytes(phys))
                        .font(.system(size: metrics.isCompactWidth ? 14 : 15.5, weight: .light, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    HStack(spacing: 5) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(MehoTheme.separator)
                                Capsule()
                                    .fill(memColor)
                                    .frame(width: max(geo.size.width * ratio, controller.isConnected ? 4 : 0))
                            }
                        }
                        .frame(height: 2.5)
                        Text("/ 50 MB")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .padding(.leading, metrics.isCompactWidth ? 9 : 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func planeGlassSwitch(
        label: String,
        icon: MehoIcon,
        isOn: Bool,
        isLoading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let iconColor: Color = isOn ? MehoTheme.accent : MehoTheme.ink
        let glyph = Group {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.70)
                    .tint(iconColor)
            } else {
                LucideIconView(icon: icon, size: 15.5, strokeWidth: 1.95)
                    .foregroundStyle(iconColor)
            }
        }
        .frame(width: 36, height: 36)
        .contentShape(Circle())

        VStack(spacing: 2) {
            if #available(iOS 26.0, *) {
                Button(action: action) { glyph }
                    .buttonStyle(.plain)
                    .glassEffect(
                        isOn
                            ? .clear.tint(MehoTheme.accent.opacity(0.34)).interactive()
                            : .clear.interactive(),
                        in: .circle
                    )
                    .accessibilityLabel("\(label): \(isOn ? "On" : "Off")")
            } else {
                Button(action: action) {
                    glyph
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isOn ? MehoTheme.accent.opacity(0.45) : MehoTheme.separator,
                                    lineWidth: 0.75
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(label): \(isOn ? "On" : "Off")")
            }
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(isOn ? MehoTheme.accent : MehoTheme.secondary)
                .lineLimit(1)
        }
    }

    private var heroStatusMeta: some View {
        HStack(spacing: 7) {
            if controller.isSplitTunnelActive {
                HStack(spacing: 3) {
                    LucideIconView(icon: .network, size: 10.5, strokeWidth: 1.8)
                    Text("Split Tunnel")
                        .lineLimit(1)
                }
            } else {
                HStack(spacing: 3) {
                    LucideIconView(icon: .globe, size: 10.5, strokeWidth: 1.8)
                    Text(metrics.isCompactWidth
                         ? controller.ruleSwitches.countryMode.rawValue.uppercased()
                         : controller.ruleSwitches.countryMode.shortLabel)
                        .lineLimit(1)
                }
            }
            if controller.isConnected {
                HStack(spacing: 3) {
                    LucideIconView(icon: .clock, size: 10.5, strokeWidth: 1.8)
                    Text(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds))
                        .monospacedDigit()
                        .lineLimit(1)
                }
                HStack(spacing: 2.5) {
                    LucideIconView(icon: .arrowUpDown, size: 10.5, strokeWidth: 1.8)
                    Text("\(controller.tunnelStatus.connectionsCount)")
                        .monospacedDigit()
                        .lineLimit(1)
                }
            } else {
                Text("Proxy · Tailnet")
                    .lineLimit(1)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(MehoTheme.secondary)
    }

    private func telemetryColumn(icon: MehoIcon, accessibilityLabel: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LucideIconView(icon: icon, size: 11.5, strokeWidth: 1.8)
                .foregroundStyle(MehoTheme.secondary)
                .frame(height: 13, alignment: .leading)
                .accessibilityLabel(accessibilityLabel)
            Text(value)
                .font(.system(size: metrics.isCompactWidth ? 14 : 15.5, weight: .light, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, metrics.isCompactWidth ? 7 : 10)
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(MehoTheme.separator)
            .frame(width: MehoTheme.hairline, height: 36)
    }

    private var modePicker: some View {
        let mode = controller.tunnelStatus.routingMode
        let proxyOn = controller.isProxyActive
        let isSplit = controller.isSplitTunnelActive
        let modeIcon: MehoIcon = isSplit ? .network : (mode == .rule ? .slidersHorizontal : (mode == .global ? .globe : .zap))
        let options = RoutingMode.allCases.map { item in
            MehoPopoverOption(
                value: item,
                title: item.title,
                subtitle: item.subtitle,
                icon: item == .rule ? .slidersHorizontal : (item == .global ? .globe : .zap)
            )
        }
        return MehoAnchoredPicker(
            title: "Proxy Routing Mode",
            options: options,
            selection: mode,
            onSelect: { picked in Task { await controller.setMode(picked) } }
        ) {
            HStack(spacing: 4) {
                LucideIconView(icon: modeIcon, size: 14, strokeWidth: 1.85)
                    .foregroundStyle(proxyOn ? MehoTheme.ink : MehoTheme.secondary)
                if !metrics.isUltraCompact {
                    Text(isSplit ? "Split" : mode.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(proxyOn ? MehoTheme.ink : MehoTheme.secondary)
                        .fixedSize()
                }
                LucideIconView(icon: .chevronDown, size: 11.5)
                    .foregroundStyle(MehoTheme.secondary)
            }
            .frame(minHeight: 34)
            .padding(.horizontal, 4)
            .opacity(proxyOn ? 1.0 : 0.55)
            .contentShape(Rectangle())
        }
        .disabled(!proxyOn)
        .accessibilityLabel(isSplit ? "Routing Mode: Split Tunnel" : "Routing Mode: \(mode.title)")
    }

    private var statusColor: Color {
        switch controller.vpnStatus {
        case .connected: return MehoTheme.accent
        case .connecting, .reasserting, .disconnecting: return MehoTheme.amber
        default: return MehoTheme.ink.opacity(0.25)
        }
    }
}
