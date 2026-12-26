import SwiftUI

struct ProxiesView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme

    private var nodeLookup: [String: ProxyItem] {
        Dictionary(uniqueKeysWithValues: (controller.proxyGroups + controller.standaloneNodes).map { ($0.name, $0) })
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !controller.isConnected {
                    MehoCard {
                        HStack(spacing: 12) {
                            LucideIconView(icon: .network, size: 20)
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tunnel Disconnected")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("Connect from Overview to inspect live VLESS and Tailscale nodes.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                } else {
                    ForEach(controller.proxyGroups) { group in
                        groupCard(group)
                    }

                    if !controller.standaloneNodes.isEmpty {
                        nodesCard
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .background(MehoTheme.canvasBackground(scheme).ignoresSafeArea())
        .navigationTitle("Proxies")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await controller.fetchProxies() }
                } label: {
                    LucideIconView(icon: .refreshCw, size: 16)
                }
                .disabled(!controller.isConnected)
            }
        }
        .task {
            if controller.isConnected {
                await controller.fetchProxies()
            }
        }
    }

    private func groupCard(_ group: ProxyItem) -> some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.name)
                            .font(.system(size: 15, weight: .semibold))
                        Text("\(group.type) · Current: \(group.now ?? "-")")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await controller.testGroupDelays(group) }
                    } label: {
                        HStack(spacing: 5) {
                            LucideIconView(icon: .zap, size: 13)
                            Text("Test")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(MehoTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(MehoTheme.accent)
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                    ForEach(group.all ?? [], id: \.self) { memberName in
                        let selected = group.now == memberName
                        let node = nodeLookup[memberName]
                        let testing = controller.testingProxies.contains(memberName)
                        Button {
                            if group.selectable {
                                Task { await controller.selectProxy(group: group.name, proxy: memberName) }
                            } else {
                                Task { await controller.testDelay(proxy: memberName) }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(memberName)
                                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if selected {
                                        LucideIconView(icon: .check, size: 13, strokeWidth: 2.0)
                                            .foregroundStyle(MehoTheme.accent)
                                    }
                                }
                                HStack {
                                    Text(node?.type ?? "Node")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if testing {
                                        ProgressView()
                                            .scaleEffect(0.65)
                                    } else if let delay = node?.delay, delay > 0 {
                                        Text("\(delay) ms")
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .foregroundStyle(MehoTheme.delayColor(delay))
                                    } else {
                                        Text("—")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                                    .fill(selected ? MehoTheme.accent.opacity(scheme == .dark ? 0.20 : 0.12) : Color.secondary.opacity(0.08))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                                    .strokeBorder(selected ? MehoTheme.accent.opacity(0.82) : Color.clear, lineWidth: 1.25)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var nodesCard: some View {
        let interesting = controller.standaloneNodes.filter {
            !["Direct", "Reject", "RejectDrop", "Pass", "Compatible"].contains($0.type)
        }
        return Group {
            if !interesting.isEmpty {
                MehoCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("All Outbounds")
                            .font(.system(size: 14, weight: .semibold))
                        ForEach(interesting) { node in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name)
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text(node.type)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(node.type.lowercased() == "tailscale" ? MehoTheme.violet : .secondary)
                                }
                                Spacer()
                                if controller.testingProxies.contains(node.name) {
                                    ProgressView().scaleEffect(0.75)
                                } else {
                                    Button {
                                        Task { await controller.testDelay(proxy: node.name) }
                                    } label: {
                                        Text(node.delay > 0 ? "\(node.delay) ms" : "Ping")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(node.delay > 0 ? MehoTheme.delayColor(node.delay) : MehoTheme.accent)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(Color.secondary.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
    }
}
