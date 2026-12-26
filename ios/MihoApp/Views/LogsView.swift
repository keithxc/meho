import SwiftUI

enum LogLevelFilter: String, CaseIterable {
    case all
    case info
    case warning
    case error

    var title: String {
        switch self {
        case .all: return "All Levels"
        case .info: return "Info+"
        case .warning: return "Warnings+"
        case .error: return "Errors Only"
        }
    }
}

struct LogsView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    @State private var filter: LogLevelFilter = .all
    @State private var query: String = ""
    @State private var confirmResetTailscale = false

    private var filteredLogs: [LogEntry] {
        controller.logs.reversed().filter { entry in
            let levelOK: Bool = switch filter {
            case .all: true
            case .info: entry.level != "debug"
            case .warning: entry.level == "warning" || entry.level == "error"
            case .error: entry.level == "error"
            }
            guard levelOK else { return false }
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return entry.message.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if let authURL = controller.tailscaleAuthURL, let url = URL(string: authURL) {
                MihoCard {
                    HStack(spacing: 10) {
                        LucideIconView(icon: .lock, size: 16)
                            .foregroundStyle(MihoTheme.violet)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tailscale / Headscale Auth URL Detected")
                                .font(.system(size: 13, weight: .semibold))
                            Text(authURL)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button("Open") { openURL(url) }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }

            HStack(spacing: 8) {
                TextField("Filter logs (e.g. Tailscale, DNS, VLESS)", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(9)
                    .background(MihoTheme.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(MihoTheme.hairlineRim(scheme), lineWidth: 1)
                    )

                levelPicker
            }
            .padding(.horizontal, 16)
            .padding(.top, controller.tailscaleAuthURL == nil ? 12 : 0)

            List(filteredLogs) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(entry.timestamp)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text(entry.level.uppercased())
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(levelColor(entry.level))
                    }
                    Text(entry.message)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }
                .listRowBackground(MihoTheme.cardSurface(scheme))
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .background(MihoTheme.canvasBackground(scheme).ignoresSafeArea())
        .navigationTitle("Logs")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    let dump = filteredLogs.map { "[\($0.timestamp)] [\($0.level.uppercased())] \($0.message)" }.joined(separator: "\n")
                    UIPasteboard.general.string = dump
                    controller.noticeBanner = "Copied \(filteredLogs.count) log lines"
                } label: {
                    LucideIconView(icon: .copy, size: 16)
                }
                Button {
                    Task { await controller.clearLogs() }
                } label: {
                    LucideIconView(icon: .trash2, size: 16)
                }
                Button("Reset TS") {
                    confirmResetTailscale = true
                }
                .font(.system(size: 12.5, weight: .medium))
            }
        }
        .confirmationDialog(
            "Reset Tailscale Node State?",
            isPresented: $confirmResetTailscale,
            titleVisibility: .visible
        ) {
            Button("Clear Tailscale State", role: .destructive) {
                controller.resetTailscaleState()
            }
        } message: {
            Text("Deletes saved tsnet node keys in App Group. Disconnect and reconnect to re-register with Headscale.")
        }
    }

    private var levelPicker: some View {
        let options = LogLevelFilter.allCases.map {
            MihoPopoverOption(value: $0, title: $0.title)
        }
        return MihoAnchoredPicker(
            title: "Log Level",
            options: options,
            selection: filter,
            onSelect: { filter = $0 }
        ) {
            HStack(spacing: 5) {
                Text(filter.title)
                    .font(.system(size: 12.5, weight: .semibold))
                LucideIconView(icon: .chevronDown, size: 13)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(MihoTheme.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(MihoTheme.hairlineRim(scheme), lineWidth: 1)
            )
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "error": return MihoTheme.crimson
        case "warning": return MihoTheme.amber
        case "info": return MihoTheme.accent
        default: return .secondary
        }
    }
}
