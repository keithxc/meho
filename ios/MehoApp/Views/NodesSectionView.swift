import SwiftUI

struct NodesSectionView: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore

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
                subtitle: proxyGroup.map { "\($0.type) · \(privacy.text($0.now ?? "-"))" }
            ) {
                HStack(spacing: 16) {
                    Button("Ping All") {
                        if let g = proxyGroup {
                            Task { await controller.testGroupDelays(g) }
                        } else {
                            Task { await controller.testAllNodes() }
                        }
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(controller.isConnected ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                    .buttonStyle(.plain)
                    .disabled(!controller.isConnected)

                    Button("+ Add", action: onAddVLESS)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(MehoTheme.accent)
                        .buttonStyle(.plain)
                }
            }
            MehoHairline()

            if controller.editableVLESSNodes.isEmpty {
                Button(action: onAddVLESS) {
                    HStack {
                        Text("No VLESS nodes configured — tap to paste vless:// link")
                            .font(.system(size: 13.5))
                            .foregroundStyle(MehoTheme.secondary)
                        Spacer()
                        LucideIconView(icon: .plus, size: 15).foregroundStyle(MehoTheme.accent)
                    }
                    .frame(minHeight: 50)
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
                subtitle: controller.editableTailscaleNode.map {
                    "\($0.hostname) · \(privacy.domain("*.\($0.baseDomain)"))"
                }
            ) {
                HStack(spacing: 16) {
                    if let ts = controller.editableTailscaleNode {
                        Button("Ping") {
                            Task { await controller.testDelay(proxy: ts.name) }
                        }
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(controller.isConnected ? MehoTheme.secondary : MehoTheme.secondary.opacity(0.35))
                        .buttonStyle(.plain)
                        .disabled(!controller.isConnected)
                    }
                    Button("Edit", action: onEditTailscale)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(MehoTheme.accent)
                        .buttonStyle(.plain)
                }
            }
            MehoHairline()

            tailscaleRow
            MehoHairline()
        }
    }

    private func vlessRow(_ node: EditableVLESSNode) -> some View {
        let live = liveNodeMap[node.name]
        let isSelected = proxyGroup?.now == node.name
        let testing = controller.testingProxies.contains(node.name)

        return HStack(spacing: 12) {
            Button {
                if controller.isConnected, let pg = proxyGroup, pg.selectable {
                    Task { await controller.selectProxy(group: pg.name, proxy: node.name) }
                } else if controller.isConnected {
                    Task { await controller.testDelay(proxy: node.name) }
                }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(isSelected ? MehoTheme.accent : MehoTheme.ink.opacity(0.16))
                        .frame(width: 7, height: 7)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(privacy.text(node.name))
                            .font(.system(size: 15, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(MehoTheme.ink)
                            .lineLimit(1)
                        Text("\(privacy.endpoint(server: node.server, port: node.port)) · \(node.security.uppercased())")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    delayLabel(delay: live?.delay ?? 0, testing: testing)
                }
                .frame(minHeight: 54)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { onEditVLESS(node) } label: {
                LucideIconView(icon: .slidersHorizontal, size: 15)
                    .foregroundStyle(MehoTheme.secondary)
                    .frame(width: 34, height: 40)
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
                HStack(spacing: 12) {
                    Circle()
                        .fill(controller.isConnected ? MehoTheme.accent : MehoTheme.ink.opacity(0.18))
                        .frame(width: 7, height: 7)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(ts.controlURL.isEmpty ? "Official Tailscale Control Plane" : privacy.url(ts.controlURL))
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(MehoTheme.ink)
                            .lineLimit(1)
                        Text(privacy.text(controller.tailscaleNote ?? (controller.isConnected ? "Connected inside single tunnel" : "Embedded tsnet ready")))
                            .font(.system(size: 12))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if let members = tailnetGroup?.all, members.count > 1 {
                        HStack(spacing: 12) {
                            ForEach(members, id: \.self) { m in
                                let picked = activeMember == m
                                Button(m) {
                                    Task { await controller.selectProxy(group: "TAILNET", proxy: m) }
                                }
                                .font(.system(size: 12.5, weight: picked ? .semibold : .regular))
                                .foregroundStyle(picked ? MehoTheme.accent : MehoTheme.secondary)
                                .buttonStyle(.plain)
                                .disabled(!controller.isConnected)
                            }
                        }
                    }

                    delayLabel(delay: live?.delay ?? 0, testing: testing)
                }
                .frame(minHeight: 54)
            } else {
                Button(action: onEditTailscale) {
                    HStack {
                        Text("Configure self-hosted Headscale / Tailscale")
                            .font(.system(size: 13.5))
                            .foregroundStyle(MehoTheme.secondary)
                        Spacer()
                        LucideIconView(icon: .plus, size: 15).foregroundStyle(MehoTheme.accent)
                    }
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func delayLabel(delay: Int, testing: Bool) -> some View {
        if testing {
            ProgressView()
                .scaleEffect(0.7)
                .frame(width: 52, alignment: .trailing)
        } else if delay > 0 && delay < 65535 {
            Text("\(delay) ms")
                .font(.system(size: 13.5, weight: .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(MehoTheme.delayColor(delay))
                .frame(minWidth: 56, alignment: .trailing)
        } else {
            Text("—")
                .font(.system(size: 13.5, design: .monospaced))
                .foregroundStyle(MehoTheme.secondary.opacity(0.6))
                .frame(minWidth: 56, alignment: .trailing)
        }
    }
}
