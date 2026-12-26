import SwiftUI

struct NodesSectionView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme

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
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14)], spacing: 14) {
            vlessCard
            tailscaleCard
        }
    }

    private var vlessCard: some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    LucideIconView(icon: .globe, size: 16).foregroundStyle(MehoTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("VLESS Nodes (PROXY)")
                            .font(.system(size: 14.5, weight: .semibold))
                        if let active = proxyGroup?.now {
                            Text("\(proxyGroup?.type ?? "Group") · Active: \(active)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        if let group = proxyGroup {
                            Task { await controller.testGroupDelays(group) }
                        } else {
                            Task { await controller.testAllNodes() }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            LucideIconView(icon: .zap, size: 12.5)
                            Text("Ping").font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(MehoTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(MehoTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.isConnected)

                    Button(action: onAddVLESS) {
                        HStack(spacing: 4) {
                            LucideIconView(icon: .plus, size: 13)
                            Text("Add").font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(MehoTheme.emerald.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(MehoTheme.emerald)
                    }
                    .buttonStyle(.plain)
                }

                if controller.editableVLESSNodes.isEmpty {
                    Text("No VLESS nodes yet — tap Add to paste a vless:// link.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 8) {
                        ForEach(controller.editableVLESSNodes) { node in
                            vlessRow(node)
                        }
                    }
                }
            }
        }
    }

    private func vlessRow(_ node: EditableVLESSNode) -> some View {
        let live = liveNodeMap[node.name]
        let isSelected = proxyGroup?.now == node.name
        let testing = controller.testingProxies.contains(node.name)

        return HStack(spacing: 10) {
            Button {
                if controller.isConnected, let pg = proxyGroup, pg.selectable {
                    Task { await controller.selectProxy(group: pg.name, proxy: node.name) }
                } else if controller.isConnected {
                    Task { await controller.testDelay(proxy: node.name) }
                }
            } label: {
                HStack(spacing: 8) {
                    if isSelected {
                        LucideIconView(icon: .check, size: 13, strokeWidth: 2.2)
                            .foregroundStyle(MehoTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(node.name)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(node.server):\(node.port) · \(node.security.uppercased())")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    delayBadge(delay: live?.delay ?? 0, testing: testing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { onEditVLESS(node) } label: {
                LucideIconView(icon: .slidersHorizontal, size: 14)
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(node.name)")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                .fill(isSelected ? MehoTheme.accent.opacity(scheme == .dark ? 0.18 : 0.11) : Color.secondary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                .strokeBorder(isSelected ? MehoTheme.accent.opacity(0.75) : Color.clear, lineWidth: 1.2)
        )
    }

    private var tailscaleCard: some View {
        let ts = controller.editableTailscaleNode
        let tsName = ts?.name ?? "TAILSCALE"
        let live = liveNodeMap[tsName]
        let testing = controller.testingProxies.contains(tsName)
        let activeMember = tailnetGroup?.now ?? tsName

        return MehoCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    LucideIconView(icon: .lock, size: 16).foregroundStyle(MehoTheme.violet)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Tailscale / Headscale (TAILNET)")
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(ts != nil ? "Node: \(ts!.hostname) · MagicDNS *.\(ts!.baseDomain)" : "Not configured")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action: onEditTailscale) {
                        HStack(spacing: 4) {
                            LucideIconView(icon: .slidersHorizontal, size: 12.5)
                            Text("Edit").font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(MehoTheme.violet.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(MehoTheme.violet)
                    }
                    .buttonStyle(.plain)
                }

                if let ts {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ts.controlURL.isEmpty ? "Official Tailscale Control Plane" : ts.controlURL)
                                .font(.system(size: 12, design: .monospaced))
                                .lineLimit(1)
                            Text(controller.tailscaleNote ?? (controller.isConnected ? "Embedded tsnet active in single tunnel" : "Ready — connects alongside VLESS"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            Task { await controller.testDelay(proxy: ts.name) }
                        } label: {
                            delayBadge(delay: live?.delay ?? 0, testing: testing)
                        }
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                    }
                    .padding(11)
                    .background(MehoTheme.violet.opacity(scheme == .dark ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous))

                    if let members = tailnetGroup?.all, members.count > 1 {
                        HStack(spacing: 8) {
                            ForEach(members, id: \.self) { m in
                                let picked = activeMember == m
                                Button {
                                    Task { await controller.selectProxy(group: "TAILNET", proxy: m) }
                                } label: {
                                    HStack(spacing: 5) {
                                        if picked { LucideIconView(icon: .check, size: 12, strokeWidth: 2.0) }
                                        Text(m).font(.system(size: 12, weight: picked ? .semibold : .medium))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(picked ? MehoTheme.violet.opacity(0.20) : Color.secondary.opacity(0.10))
                                    )
                                    .foregroundStyle(picked ? MehoTheme.violet : .primary)
                                }
                                .buttonStyle(.plain)
                                .disabled(!controller.isConnected)
                            }
                            Spacer()
                        }
                    }
                } else {
                    Button(action: onEditTailscale) {
                        HStack(spacing: 6) {
                            LucideIconView(icon: .plus, size: 14)
                            Text("Configure Headscale / Tailscale")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(MehoTheme.violet.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(MehoTheme.violet)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func delayBadge(delay: Int, testing: Bool) -> some View {
        if testing {
            ProgressView().scaleEffect(0.7)
                .frame(width: 48)
        } else if delay > 0 && delay < 65535 {
            Text("\(delay) ms")
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(MehoTheme.delayColor(delay))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(MehoTheme.delayColor(delay).opacity(0.14), in: Capsule())
        } else {
            Text("Ping")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.secondary.opacity(0.12), in: Capsule())
        }
    }
}
