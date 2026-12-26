import SwiftUI

enum MehoTab: String, CaseIterable, Identifiable {
    case dashboard
    case proxies
    case config
    case logs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Overview"
        case .proxies: return "Proxies"
        case .config: return "Config"
        case .logs: return "Logs"
        }
    }

    var icon: MehoIcon {
        switch self {
        case .dashboard: return .shield
        case .proxies: return .network
        case .config: return .fileCode
        case .logs: return .terminal
        }
    }
}

@main
struct MehoApp: App {
    @StateObject private var controller = VPNController()

    var body: some Scene {
        WindowGroup {
            MehoRootView(controller: controller)
                .tint(MehoTheme.accent)
        }
    }
}

struct MehoRootView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTab: MehoTab = .dashboard

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                splitLayout
            } else {
                tabLayout
            }
        }
    }

    private var splitLayout: some View {
        NavigationSplitView {
            List(MehoTab.allCases, selection: Binding<MehoTab?>(
                get: { selectedTab },
                set: { if let v = $0 { selectedTab = v } }
            )) { tab in
                HStack(spacing: 10) {
                    LucideIconView(icon: tab.icon, size: 17, strokeWidth: 1.8)
                    Text(tab.title)
                        .font(.system(size: 15, weight: .medium))
                    Spacer()
                    if tab == .dashboard {
                        Circle()
                            .fill(controller.isConnected ? MehoTheme.emerald : Color.secondary.opacity(0.4))
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.vertical, 4)
                .tag(tab)
            }
            .navigationTitle("Meho")
            .listStyle(.sidebar)
        } detail: {
            detailView(for: selectedTab)
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var tabLayout: some View {
        TabView(selection: $selectedTab) {
            ForEach(MehoTab.allCases) { tab in
                NavigationStack {
                    detailView(for: tab)
                }
                .tabItem {
                    Text(tab.title)
                }
                .tag(tab)
            }
        }
    }

    @ViewBuilder
    private func detailView(for tab: MehoTab) -> some View {
        switch tab {
        case .dashboard:
            DashboardView(controller: controller)
        case .proxies:
            ProxiesView(controller: controller)
        case .config:
            ConfigView(controller: controller)
        case .logs:
            LogsView(controller: controller)
        }
    }
}
