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
                        .foregroundStyle(snap.connected ? MehoTheme.ink : Color.white)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(snap.connected ? MehoTheme.subtleFill : MehoTheme.accent)
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(snap.connected ? MehoTheme.separator : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 8)

            MehoHairline()

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(snap.statusText)
                        .font(.system(size: 16, weight: .light))
                        .foregroundStyle(MehoTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(snap.routingMode.title)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(snap.connected ? MehoTheme.accent : MehoTheme.secondary)
                }

                VStack(spacing: 3) {
                    compactNodeRow(label: snap.activeProxyName, delay: snap.activeProxyDelayMs)
                    compactNodeRow(label: snap.tailscaleHostname, delay: snap.tailscaleDelayMs)
                }
            }
            .padding(.vertical, 8)

            Spacer(minLength: 2)
            MehoHairline()

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(snap.connected ? "↓ \(MehoFormat.speed(snap.downSpeed))" : "VLESS + Tailnet")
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
                    .font(.system(size: 20, weight: .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                HStack(spacing: 6) {
                    if snap.connected {
                        LucideIconView(icon: .clock, size: 10.5, strokeWidth: 1.8)
                        Text(MehoFormat.uptime(snap.uptimeSeconds))
                            .monospacedDigit()
                        LucideIconView(icon: .arrowUpDown, size: 10.5, strokeWidth: 1.8)
                        Text("\(snap.connectionsCount)")
                            .monospacedDigit()
                    } else {
                        Text("VLESS + Tailnet")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
                .padding(.top, 2)

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Button(intent: ToggleMehoVPNIntent()) {
                        HStack(spacing: 5) {
                            LucideIconView(icon: .power, size: 12.5, strokeWidth: 2.0)
                            Text(snap.connected ? "Stop" : "Connect")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(
                            Capsule()
                                .fill(snap.connected ? MehoTheme.subtleFill : MehoTheme.accent)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(snap.connected ? MehoTheme.separator : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(snap.connected ? MehoTheme.ink : Color.white)
                    }
                    .buttonStyle(.plain)

                    Button(intent: CycleMehoModeIntent()) {
                        HStack(spacing: 4) {
                            LucideIconView(icon: modeIcon, size: 12, strokeWidth: 1.85)
                            Text(snap.routingMode.title)
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(Capsule().fill(MehoTheme.subtleFill))
                        .overlay(Capsule().strokeBorder(MehoTheme.separator, lineWidth: 0.75))
                        .foregroundStyle(MehoTheme.ink)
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
                mediumNodeRow(tag: "PROXY", name: snap.activeProxyName, delay: snap.activeProxyDelayMs)
                MehoHairline().padding(.vertical, 6)
                mediumNodeRow(tag: "TAILNET", name: snap.tailscaleHostname, delay: snap.tailscaleDelayMs)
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
                    HStack {
                        HStack(spacing: 3) {
                            LucideIconView(icon: .cpu, size: 10.5, strokeWidth: 1.8)
                                .foregroundStyle(MehoTheme.secondary)
                            Text("MEM")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(MehoTheme.secondary)
                        }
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
        Gauge(value: snap.connected ? max(snap.memoryRatio, 0.05) : 0, in: 0...1) {
            Image(systemName: snap.connected ? "network" : "power")
        } currentValueLabel: {
            Text(snap.connected ? "\(Int(round(Double(snap.physFootprintBytes) / (1024 * 1024))))M" : "OFF")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    private var rectangularLockWidget: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: snap.connected ? "network" : "power")
                    .font(.system(size: 11, weight: .semibold))
                Text("Meho · \(snap.statusText)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            Text("\(snap.activeProxyName) \(delayShort(snap.activeProxyDelayMs)) · \(snap.tailscaleHostname)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("\(MehoFormat.megabytes(snap.physFootprintBytes)) / 50 MB · \(snap.routingMode.title)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Helpers

    private func compactNodeRow(label: String, delay: Int) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(MehoTheme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(delayShort(delay))
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(snap.connected && delay > 0 ? MehoTheme.delayColor(delay) : MehoTheme.secondary.opacity(0.6))
        }
    }

    private func mediumNodeRow(tag: String, name: String, delay: Int) -> some View {
        HStack(spacing: 6) {
            Text(tag)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.3)
                .foregroundStyle(MehoTheme.secondary)
                .frame(width: 46, alignment: .leading)
            Text(name)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(MehoTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(delayShort(delay))
                .font(.system(size: 11.5, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(snap.connected && delay > 0 ? MehoTheme.delayColor(delay) : MehoTheme.secondary.opacity(0.6))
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
