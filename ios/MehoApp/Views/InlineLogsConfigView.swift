import SwiftUI
import UniformTypeIdentifiers

enum LogLevelFilter: String, CaseIterable {
    case all, info, warning, error
    var title: String {
        switch self {
        case .all: return "All"
        case .info: return "Info+"
        case .warning: return "Warn+"
        case .error: return "Errors"
        }
    }
}

struct InlineLogsConfigView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme

    @State private var logsExpanded = false
    @State private var configExpanded = false
    @State private var logFilter: LogLevelFilter = .all
    @State private var logQuery = ""
    @State private var importURLText = ""
    @State private var showFileImporter = false

    private var filteredLogs: [LogEntry] {
        controller.logs.reversed().filter { entry in
            let levelOK: Bool = switch logFilter {
            case .all: true
            case .info: entry.level != "debug"
            case .warning: entry.level == "warning" || entry.level == "error"
            case .error: entry.level == "error"
            }
            guard levelOK else { return false }
            let q = logQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            return q.isEmpty || entry.message.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            logsCard
            rawConfigCard
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.yaml, .plainText, .data],
            allowsMultipleSelection: false
        ) { handleFileImport($0) }
    }

    private var logsCard: some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { logsExpanded.toggle() }
                    } label: {
                        HStack(spacing: 8) {
                            LucideIconView(icon: .terminal, size: 15).foregroundStyle(MehoTheme.accent)
                            Text("Live Logs (\(filteredLogs.count))")
                                .font(.system(size: 14, weight: .semibold))
                            LucideIconView(icon: logsExpanded ? .chevronDown : .chevronRight, size: 14)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    logLevelPicker

                    Button {
                        let dump = filteredLogs.map { "[\($0.timestamp)] [\($0.level.uppercased())] \($0.message)" }.joined(separator: "\n")
                        UIPasteboard.general.string = dump
                        controller.noticeBanner = "Copied \(filteredLogs.count) log lines"
                    } label: {
                        LucideIconView(icon: .copy, size: 14).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await controller.clearLogs() }
                    } label: {
                        LucideIconView(icon: .trash2, size: 14).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                if logsExpanded {
                    TextField("Filter logs (Tailscale, DNS, VLESS...)", text: $logQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(8)
                        .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .font(.system(size: 12.5))
                }

                let previewSlice = Array(filteredLogs.prefix(logsExpanded ? 80 : 4))
                if previewSlice.isEmpty {
                    Text(controller.isConnected ? "No log entries match filter." : "Connect VPN to stream live Mihomo & Tailscale logs.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            ForEach(previewSlice) { entry in
                                HStack(alignment: .top, spacing: 6) {
                                    Text(entry.timestamp)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(entry.level.prefix(4).uppercased())
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(levelColor(entry.level))
                                        .frame(width: 34, alignment: .leading)
                                    Text(entry.message)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: logsExpanded ? 320 : 92)
                }
            }
        }
    }

    private var rawConfigCard: some View {
        MehoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { configExpanded.toggle() }
                    } label: {
                        HStack(spacing: 8) {
                            LucideIconView(icon: .fileCode, size: 15).foregroundStyle(MehoTheme.violet)
                            Text("Advanced: URL Import & Raw YAML")
                                .font(.system(size: 14, weight: .semibold))
                            if controller.configDirty {
                                Text("Unsaved")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(MehoTheme.amber)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(MehoTheme.amber.opacity(0.16), in: Capsule())
                            }
                            LucideIconView(icon: configExpanded ? .chevronDown : .chevronRight, size: 14)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if configExpanded {
                        Button {
                            Task { await controller.saveAndReload() }
                        } label: {
                            Text(controller.isConnected ? "Save & Reload" : "Save")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(MehoTheme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if configExpanded {
                    HStack(spacing: 8) {
                        TextField("Subscription / clash_qr_server URL", text: $importURLText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(8)
                            .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .font(.system(size: 12.5))
                        Button {
                            Task { await controller.importConfigFromURL(importURLText) }
                        } label: {
                            if controller.isImportingURL {
                                ProgressView().frame(width: 38, height: 34)
                            } else {
                                LucideIconView(icon: .download, size: 15)
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 34)
                                    .background(MehoTheme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(controller.isImportingURL || importURLText.trimmingCharacters(in: .whitespaces).isEmpty)

                        Button {
                            if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                controller.configText = clip
                                controller.configDirty = true
                                controller.syncParsedConfigState()
                                controller.noticeBanner = "Pasted YAML — tap Save to apply"
                            }
                        } label: {
                            LucideIconView(icon: .clipboard, size: 15)
                                .frame(width: 36, height: 34)
                                .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button { showFileImporter = true } label: {
                            LucideIconView(icon: .folderOpen, size: 15)
                                .frame(width: 36, height: 34)
                                .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    TextEditor(text: Binding(
                        get: { controller.configText },
                        set: {
                            controller.configText = $0
                            controller.configDirty = true
                        }
                    ))
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 280)
                    .padding(8)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private var logLevelPicker: some View {
        let options = LogLevelFilter.allCases.map { MehoPopoverOption(value: $0, title: $0.title) }
        return MehoAnchoredPicker(
            title: "Log Level",
            options: options,
            selection: logFilter,
            onSelect: { logFilter = $0 }
        ) {
            HStack(spacing: 4) {
                Text(logFilter.title).font(.system(size: 11.5, weight: .semibold))
                LucideIconView(icon: .chevronDown, size: 11)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "error": return MehoTheme.crimson
        case "warning": return MehoTheme.amber
        case "info": return MehoTheme.accent
        default: return .secondary
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                controller.configText = try String(contentsOf: url, encoding: .utf8)
                controller.configDirty = true
                controller.syncParsedConfigState()
                controller.noticeBanner = "Imported \(url.lastPathComponent) — tap Save to apply"
            } catch {
                controller.errorBanner = "Read file failed: \(error.localizedDescription)"
            }
        case .failure(let error):
            controller.errorBanner = "File import failed: \(error.localizedDescription)"
        }
    }
}
