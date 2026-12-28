import SwiftUI

struct NodesSectionView: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.mehoMetrics) private var metrics

    let onAddVLESS: () -> Void
    let onEditVLESS: (EditableVLESSNode) -> Void
    let onEditTailscale: () -> Void

    private var liveNodeMap: [String: ProxyItem] {
        Dictionary(uniqueKeysWithValues: (controller.proxyGroups + controller.standaloneNodes).map { ($0.name, $0) })
    }

    private var proxyGroup: ProxyItem? {
        controller.proxyGroups.first(where: { $0.name == "PROXY" })
    }

    private var tailnetGroup: ProxyItem? {
        controller.proxyGroups.first(where: { $0.name == "TAILNET" })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // VLESS section
            MehoSectionHeader(
                "VLESS · PROXY",
                subtitle: controller.isSplitTunnelActive
                    ? "Bypassed (Split Tunnel)"
                    : proxyGroup.map { group in
                        let active = privacy.text(group.now ?? "-")
                        return metrics.isCompactWidth ? active : "\(group.type) · \(active)"
                    }
            ) {
                HStack(spacing: 2) {
                    Button {
                        if let g = proxyGroup {
                            Task { await controller.testGroupDelays(g) }
                        } else {
                            Task { await controller.testAllNodes() }
                        }
                    } label: {
                        LucideIconView(icon: .gauge, size: 14)
                            .foregroundStyle(controller.isProxyActive ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.isProxyActive)
                    .accessibilityLabel("Ping All VLESS Nodes")

                    Button(action: onAddVLESS) {
                        LucideIconView(icon: .plus, size: 14.5, strokeWidth: 1.9)
                            .foregroundStyle(MehoTheme.accent)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add VLESS Node")
                }
            }
            MehoHairline()

            if controller.editableVLESSNodes.isEmpty {
                Button(action: onAddVLESS) {
                    HStack {
                        Text("No VLESS nodes — tap + to paste vless://")
                            .font(.system(size: 13.5))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                        Spacer()
                        LucideIconView(icon: .plus, size: 15).foregroundStyle(MehoTheme.accent)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                MehoHairline()
            } else {
                ForEach(controller.editableVLESSNodes) { node in
                    vlessRow(node)
                    MehoHairline()
                }
            }

            // Tailscale / Headscale section
            MehoSectionHeader(
                "TAILSCALE · TAILNET",
                subtitle: controller.editableTailscaleNode.map { ts in
                    metrics.isCompactWidth
                        ? ts.hostname
                        : "\(ts.hostname) · \(privacy.domain("*.\(ts.baseDomain)"))"
                }
            ) {
                HStack(spacing: 2) {
                    if let ts = controller.editableTailscaleNode {
                        Button {
                            Task { await controller.testDelay(proxy: ts.name) }
                        } label: {
                            LucideIconView(icon: .gauge, size: 14)
                                .foregroundStyle(controller.isTailnetActive ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                                .frame(width: 26, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.isTailnetActive)
                        .accessibilityLabel("Ping Tailscale")
                    }
                    Button(action: onEditTailscale) {
                        LucideIconView(icon: .slidersHorizontal, size: 13.5)
                            .foregroundStyle(MehoTheme.accent)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit Tailscale")
                }
            }
            MehoHairline()

            tailscaleRow
            MehoHairline()
        }
    }

    private func vlessRow(_ node: EditableVLESSNode) -> some View {
        let live = liveNodeMap[node.name]
        let isSelected = controller.isProxyActive && proxyGroup?.now == node.name
        let testing = controller.testingProxies.contains(node.name)

        return HStack(spacing: 8) {
            Button {
                if controller.isProxyActive, let pg = proxyGroup, pg.selectable {
                    Task { await controller.selectProxy(group: pg.name, proxy: node.name) }
                } else if controller.isProxyActive {
                    Task { await controller.testDelay(proxy: node.name) }
                }
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(isSelected ? MehoTheme.accent : MehoTheme.ink.opacity(0.16))
                        .frame(width: 6, height: 6)

                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(privacy.text(node.name))
                            .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(MehoTheme.ink)
                            .lineLimit(1)
                        Text("\(privacy.endpoint(server: node.server, port: node.port)) · \(node.security.uppercased())")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 4)

                    delayLabel(delay: live?.delay ?? 0, testing: testing)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { onEditVLESS(node) } label: {
                LucideIconView(icon: .slidersHorizontal, size: 13.5)
                    .foregroundStyle(MehoTheme.secondary)
                    .frame(width: 26, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(node.name)")
        }
    }

    private var tailscaleRow: some View {
        let ts = controller.editableTailscaleNode
        let tsName = ts?.name ?? "TAILSCALE"
        let live = liveNodeMap[tsName]
        let testing = controller.testingProxies.contains(tsName)
        let activeMember = tailnetGroup?.now ?? tsName

        return Group {
            if let ts {
                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.isTailnetActive ? MehoTheme.accent : MehoTheme.ink.opacity(0.18))
                        .frame(width: 6, height: 6)

                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(ts.controlURL.isEmpty ? "Official Tailscale" : privacy.url(ts.controlURL))
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(MehoTheme.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(privacy.text(tailscaleSubtitle))
                            .font(.system(size: 11))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if controller.isTailnetActive, let members = tailnetGroup?.all, members.count > 1 {
                        tailnetRoutePicker(members: members, active: activeMember)
                    }

                    delayLabel(delay: controller.isTailnetActive ? (live?.delay ?? 0) : 0, testing: testing)
                }
                .padding(.vertical, 5)
            } else {
                Button(action: onEditTailscale) {
                    HStack {
                        Text("Configure Headscale / Tailscale")
                            .font(.system(size: 12.5))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                        Spacer()
                        LucideIconView(icon: .plus, size: 14).foregroundStyle(MehoTheme.accent)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func tailnetRoutePicker(members: [String], active: String) -> some View {
        let activeIcon: MehoIcon = active.uppercased() == "DIRECT" ? .arrowUpRight : .network
        let options = members.map { member in
            MehoPopoverOption(
                value: member,
                title: member,
                subtitle: member.uppercased() == "DIRECT" ? "Bypass embedded tsnet" : "Route Tailnet via embedded tsnet",
                icon: member.uppercased() == "DIRECT" ? .arrowUpRight : .network
            )
        }
        return MehoAnchoredPicker(
            title: "Tailnet Route",
            options: options,
            selection: active,
            onSelect: { picked in
                Task { await controller.selectProxy(group: "TAILNET", proxy: picked) }
            }
        ) {
            HStack(spacing: 3) {
                LucideIconView(icon: activeIcon, size: 14.5, strokeWidth: 1.85)
                    .foregroundStyle(MehoTheme.accent)
                LucideIconView(icon: .chevronDown, size: 11)
                    .foregroundStyle(MehoTheme.secondary)
            }
            .frame(height: 32)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .disabled(!controller.isTailnetActive)
        .accessibilityLabel("Tailnet Route: \(active)")
    }

    private var tailscaleSubtitle: String {
        if controller.isConnected && !controller.isTailnetActive {
            return "Paused (Proxy Only · tsnet off)"
        }
        if let note = controller.tailscaleNote, controller.isTailnetActive {
            return note
        }
        if controller.isSplitTunnelActive {
            return "Split Tunnel (public traffic direct)"
        }
        return controller.isTailnetActive ? "Connected inside single tunnel" : "Embedded tsnet ready"
    }

    @ViewBuilder
    private func delayLabel(delay: Int, testing: Bool) -> some View {
        if testing {
            ProgressView()
                .scaleEffect(0.7)
                .frame(width: 48, alignment: .trailing)
        } else if delay > 0 && delay < 65535 {
            Text("\(delay) ms")
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(MehoTheme.delayColor(delay))
                .fixedSize()
                .frame(minWidth: 48, alignment: .trailing)
        } else {
            Text("—")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(MehoTheme.secondary.opacity(0.6))
                .frame(minWidth: 32, alignment: .trailing)
        }
    }
}
