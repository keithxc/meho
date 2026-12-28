import AppIntents
import SwiftUI
import WidgetKit

struct MehoDashboardEntry: TimelineEntry {
    let date: Date
    let snapshot: MehoWidgetSnapshot
}

struct MehoDashboardProvider: TimelineProvider {
    func placeholder(in context: Context) -> MehoDashboardEntry {
        MehoDashboardEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (MehoDashboardEntry) -> Void) {
        if context.isPreview {
            completion(MehoDashboardEntry(date: Date(), snapshot: .placeholder))
            return
        }
        Task {
            let live = await MehoWidgetSnapshotStore.loadLiveSnapshot()
            completion(MehoDashboardEntry(date: Date(), snapshot: live))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MehoDashboardEntry>) -> Void) {
        Task {
            let live = await MehoWidgetSnapshotStore.loadLiveSnapshot()
            let now = Date()
            let entry = MehoDashboardEntry(date: now, snapshot: live)
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: live.connected ? 5 : 30, to: now)
                ?? now.addingTimeInterval(300)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}

/// Nib-inspired editorial paper/obsidian instrument panel for Home Screen & Lock Screen.
/// Interactive toggle & mode buttons work directly on the Home Screen without opening Meho.
/// Displays friendly labels & telemetry only — zero raw IPs, domains, ports, or keys.
struct MehoDashboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: MehoConstants.dashboardWidgetKind, provider: MehoDashboardProvider()) { entry in
            MehoDashboardEntryView(entry: entry)
                .containerBackground(MehoTheme.background, for: .widget)
        }
        .configurationDisplayName("Meho Dashboard")
        .description("Live tunnel status, VLESS & Tailscale latency, throughput, memory gauge, and quick toggle.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct MehoDashboardEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MehoDashboardEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallDashboard
        case .systemMedium:
            mediumDashboard
        case .accessoryCircular:
            circularLockWidget
        case .accessoryRectangular:
            rectangularLockWidget
        default:
            smallDashboard
        }
    }

    private var snap: MehoWidgetSnapshot { entry.snapshot }

    private var memColor: Color {
        let r = snap.memoryRatio
        if r > 0.80 { return MehoTheme.crimson }
        if r > 0.65 { return MehoTheme.amber }
        return MehoTheme.accent
    }

    private var modeIcon: MehoIcon {
        switch snap.routingMode {
        case .rule: return .slidersHorizontal
        case .global: return .globe
        case .direct: return .zap
        }
    }

    // MARK: - Small Home Screen Gauge

    private var smallDashboard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(snap.connected ? MehoTheme.accent : MehoTheme.ink.opacity(0.25))
                    .frame(width: 6, height: 6)
                Text("Meho")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(MehoTheme.ink)
                Text(snap.shortCountryCode)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(MehoTheme.secondary)
                Spacer(minLength: 4)
                Button(intent: ToggleMehoVPNIntent()) {
                    LucideIconView(icon: .power, size: 13, strokeWidth: 2.1)
                        .foregroundStyle(snap.connected ? MehoTheme.accent : MehoTheme.secondary)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(snap.connected ? MehoTheme.accent.opacity(0.18) : MehoTheme.subtleFill)
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(snap.connected ? MehoTheme.accent.opacity(0.55) : MehoTheme.separator, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 8)

            MehoHairline()

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(snap.statusText)
                        .font(.system(size: 15.5, weight: .light))
                        .foregroundStyle(MehoTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(snap.splitTunnel ? "Split" : (snap.proxyEnabled ? snap.routingMode.title : "Off"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(snap.connected ? MehoTheme.accent : MehoTheme.secondary)
                }

                VStack(spacing: 3) {
                    compactNodeRow(
                        label: snap.activeProxyName,
                        delay: snap.activeProxyDelayMs,
                        active: snap.proxyEnabled
                    )
                    compactNodeRow(
                        label: snap.tailscaleHostname,
                        delay: snap.tailscaleDelayMs,
                        active: snap.tailnetEnabled
                    )
                }
            }
            .padding(.vertical, 8)

            Spacer(minLength: 2)
            MehoHairline()

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(snap.connected ? "↓ \(MehoFormat.speed(snap.downSpeed))" : "Proxy · Tailnet")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(MehoTheme.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(MehoFormat.megabytes(snap.physFootprintBytes))
                        .font(.system(size: 10.5, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(MehoTheme.ink)
                }
                memoryBar(ratio: snap.memoryRatio, active: snap.connected)
            }
            .padding(.top, 7)
        }
        .padding(14)
        .foregroundStyle(MehoTheme.ink)
    }

    // MARK: - Medium Home Screen Dual-Column Instrument Panel

    private var mediumDashboard: some View {
        HStack(spacing: 0) {
            // Left control & status column
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(snap.connected ? MehoTheme.accent : MehoTheme.ink.opacity(0.25))
                        .frame(width: 6.5, height: 6.5)
                    Text("Meho")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer(minLength: 4)
                    Text(snap.shortCountryCode)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(MehoTheme.secondary)
                }

                Spacer(minLength: 6)

                Text(snap.statusText)
                    .font(.system(size: 19, weight: .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                HStack(spacing: 5) {
                    if snap.connected {
                        if snap.splitTunnel {
                            LucideIconView(icon: .network, size: 10.5, strokeWidth: 1.8)
                            Text("Split")
                        } else {
                            Text(snap.routingMode.title)
                        }
                        Text("·")
                        Text(MehoFormat.uptime(snap.uptimeSeconds))
                            .monospacedDigit()
                    } else {
                        Text("Proxy · Tailnet")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
                .padding(.top, 2)

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Button(intent: ToggleMehoProxyIntent()) {
                        planePill(label: "Proxy", icon: .globe, active: snap.proxyEnabled)
                    }
                    .buttonStyle(.plain)

                    Button(intent: ToggleMehoTailnetIntent()) {
                        planePill(label: "Tailnet", icon: .network, active: snap.tailnetEnabled)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 14)

            Rectangle()
                .fill(MehoTheme.separator)
                .frame(width: MehoTheme.hairline)

            // Right telemetry & nodes gauge column
            VStack(alignment: .leading, spacing: 0) {
                mediumNodeRow(tag: "PROXY", name: snap.activeProxyName, delay: snap.activeProxyDelayMs, active: snap.proxyEnabled)
                MehoHairline().padding(.vertical, 6)
                mediumNodeRow(tag: "TAILNET", name: snap.tailscaleHostname, delay: snap.tailscaleDelayMs, active: snap.tailnetEnabled)
                MehoHairline().padding(.vertical, 6)

                HStack(spacing: 10) {
                    HStack(spacing: 3) {
                        LucideIconView(icon: .arrowDown, size: 10.5, strokeWidth: 1.9)
                            .foregroundStyle(MehoTheme.secondary)
                        Text(MehoFormat.speed(snap.downSpeed))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    HStack(spacing: 3) {
                        LucideIconView(icon: .arrowUp, size: 10.5, strokeWidth: 1.9)
                            .foregroundStyle(MehoTheme.secondary)
                        Text(MehoFormat.speed(snap.upSpeed))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(MehoTheme.ink)

                Spacer(minLength: 6)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        LucideIconView(icon: .cpu, size: 10.5, strokeWidth: 1.8)
                            .foregroundStyle(MehoTheme.secondary)
                        Spacer()
                        Text("\(MehoFormat.megabytes(snap.physFootprintBytes)) / 50 MB")
                            .font(.system(size: 10.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(MehoTheme.secondary)
                    }
                    memoryBar(ratio: snap.memoryRatio, active: snap.connected)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
        }
        .padding(14)
        .foregroundStyle(MehoTheme.ink)
    }

    // MARK: - Lock Screen Accessories

    private var circularLockWidget: some View {
        let code: String = {
            guard snap.connected else { return "OFF" }
            if snap.proxyEnabled && snap.tailnetEnabled { return "P+T" }
            if snap.tailnetEnabled { return "TS" }
            return "PX"
        }()
        return Gauge(value: snap.connected ? max(snap.memoryRatio, 0.05) : 0, in: 0...1) {
            Image(systemName: snap.connected ? "network" : "power")
        } currentValueLabel: {
            Text(code)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    private var rectangularLockWidget: some View {
        let pDot = snap.proxyEnabled ? "●" : "○"
        let tDot = snap.tailnetEnabled ? "●" : "○"
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: snap.connected ? "network" : "power")
                    .font(.system(size: 11, weight: .semibold))
                Text("Meho · \(snap.planeSummary)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            Text("P\(pDot) \(snap.activeProxyName) · T\(tDot) \(snap.tailscaleHostname)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("\(MehoFormat.megabytes(snap.physFootprintBytes)) / 50 MB · \(snap.splitTunnel ? "Split" : snap.routingMode.title)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Helpers

    private func planePill(label: String, icon: MehoIcon, active: Bool) -> some View {
        HStack(spacing: 4) {
            LucideIconView(icon: icon, size: 11.5, strokeWidth: 1.9)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 29)
        .background(
            Capsule()
                .fill(active ? MehoTheme.accent.opacity(0.18) : MehoTheme.subtleFill)
        )
        .overlay(
            Capsule()
                .strokeBorder(active ? MehoTheme.accent.opacity(0.55) : MehoTheme.separator, lineWidth: 0.9)
        )
        .foregroundStyle(active ? MehoTheme.accent : MehoTheme.secondary)
    }

    private func compactNodeRow(label: String, delay: Int, active: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(active ? MehoTheme.accent : MehoTheme.ink.opacity(0.20))
                .frame(width: 4.5, height: 4.5)
            Text(label)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(active ? MehoTheme.ink : MehoTheme.secondary.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(active ? delayShort(delay) : (snap.connected ? "Off" : "—"))
                .font(.system(size: 10.5, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(active && delay > 0 ? MehoTheme.delayColor(delay) : MehoTheme.secondary.opacity(0.6))
        }
    }

    private func mediumNodeRow(tag: String, name: String, delay: Int, active: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? MehoTheme.accent : MehoTheme.ink.opacity(0.20))
                .frame(width: 5, height: 5)
            Text(tag)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.3)
                .foregroundStyle(active ? MehoTheme.ink : MehoTheme.secondary)
                .frame(width: 43, alignment: .leading)
            Text(name)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(active ? MehoTheme.ink : MehoTheme.secondary.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(active ? delayShort(delay) : (snap.connected ? "Off" : "—"))
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(active && delay > 0 ? MehoTheme.delayColor(delay) : MehoTheme.secondary.opacity(0.6))
        }
    }

    private func memoryBar(ratio: Double, active: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(MehoTheme.separator)
                Capsule()
                    .fill(memColor)
                    .frame(width: active ? max(geo.size.width * ratio, 4) : 0)
            }
        }
        .frame(height: 3.5)
    }

    private func delayShort(_ ms: Int) -> String {
        (snap.connected && ms > 0 && ms < 65535) ? "\(ms)ms" : "—"
    }
}
