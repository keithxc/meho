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
    @EnvironmentObject private var privacy: MehoPrivacyStore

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
            if q.isEmpty { return true }
            let searchable = privacy.text(entry.message)
            return searchable.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Live logs hairline section
            MehoSectionHeader("LIVE LOGS", subtitle: "\(filteredLogs.count)") {
                HStack(spacing: 14) {
                    logLevelPicker

                    Button("Copy") {
                        let dump = filteredLogs.map {
                            "[\($0.timestamp)] [\($0.level.uppercased())] \(privacy.text($0.message))"
                        }.joined(separator: "\n")
                        UIPasteboard.general.string = dump
                        controller.noticeBanner = privacy.isMasked
                            ? "Copied \(filteredLogs.count) redacted log lines"
                            : "Copied \(filteredLogs.count) log lines"
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(MehoTheme.secondary)
                    .buttonStyle(.plain)

                    Button("Clear") {
                        Task { await controller.clearLogs() }
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(MehoTheme.secondary)
                    .buttonStyle(.plain)

                    Button(logsExpanded ? "Collapse" : "Expand") {
                        withAnimation(.easeInOut(duration: 0.16)) { logsExpanded.toggle() }
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(MehoTheme.accent)
                    .buttonStyle(.plain)
                }
            }
            MehoHairline()

            if logsExpanded {
                TextField("Filter logs (Tailscale, DNS, VLESS...)", text: $logQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13))
                    .padding(.vertical, 10)
                MehoHairline()
            }

            let previewSlice = Array(filteredLogs.prefix(logsExpanded ? 80 : 4))
            if previewSlice.isEmpty {
                Text(controller.isConnected ? "No log entries match filter." : "Connect VPN to stream live Mihomo & Tailscale logs.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(MehoTheme.secondary)
                    .padding(.vertical, 14)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(previewSlice) { entry in
                            HStack(alignment: .top, spacing: 8) {
                                Text(entry.timestamp)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(MehoTheme.secondary)
                                Text(entry.level.prefix(4).uppercased())
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(levelColor(entry.level))
                                    .frame(width: 34, alignment: .leading)
                                Text(privacy.text(entry.message))
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(MehoTheme.ink.opacity(0.88))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(.vertical, 10)
                }
                .frame(maxHeight: logsExpanded ? 320 : 96)
            }
            MehoHairline()

            // Advanced YAML / URL Import collapsible section
            MehoSectionHeader(
                "RAW YAML & IMPORT",
                subtitle: controller.configDirty ? "Unsaved changes" : "\(controller.configText.split(separator: "\n", omittingEmptySubsequences: false).count) lines"
            ) {
                HStack(spacing: 14) {
                    if configExpanded {
                        if privacy.isMasked {
                            Button("Reveal to Edit") {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    privacy.reveal()
                                }
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(MehoTheme.accent)
                            .buttonStyle(.plain)
                        } else {
                            Button(controller.isConnected ? "Save & Reload" : "Save") {
                                Task { await controller.saveAndReload() }
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(MehoTheme.accent)
                            .buttonStyle(.plain)
                        }
                    }
                    Button(configExpanded ? "Hide" : (privacy.isMasked ? "Preview" : "Edit")) {
                        withAnimation(.easeInOut(duration: 0.16)) { configExpanded.toggle() }
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(MehoTheme.secondary)
                    .buttonStyle(.plain)
                }
            }
            MehoHairline()

            if configExpanded {
                if privacy.isMasked {
                    HStack(spacing: 8) {
                        LucideIconView(icon: .eyeOff, size: 14)
                            .foregroundStyle(MehoTheme.secondary)
                        Text("IPs, domains, ports & keys are masked. Tap Reveal to edit raw YAML.")
                            .font(.system(size: 12))
                            .foregroundStyle(MehoTheme.secondary)
                        Spacer()
                    }
                    .padding(.vertical, 10)
                    MehoHairline()

                    ScrollView {
                        Text(privacy.yaml(controller.configText))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MehoTheme.ink.opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                    }
                    .frame(minHeight: 220, maxHeight: 340)
                    MehoHairline()
                } else {
                    HStack(spacing: 12) {
                        TextField("Subscription / clash_qr_server URL", text: $importURLText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.system(size: 13))
                            .padding(.vertical, 11)

                        Button(controller.isImportingURL ? "Fetching…" : "Fetch") {
                            Task { await controller.importConfigFromURL(importURLText) }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(MehoTheme.accent)
                        .buttonStyle(.plain)
                        .disabled(controller.isImportingURL || importURLText.trimmingCharacters(in: .whitespaces).isEmpty)

                        Button("Paste") {
                            if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                controller.configText = clip
                                controller.configDirty = true
                                controller.syncParsedConfigState()
                                controller.noticeBanner = "Pasted YAML — tap Save to apply"
                            }
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(MehoTheme.secondary)
                        .buttonStyle(.plain)

                        Button("File") { showFileImporter = true }
                            .font(.system(size: 13))
                            .foregroundStyle(MehoTheme.secondary)
                            .buttonStyle(.plain)
                    }
                    MehoHairline()

                    TextEditor(text: Binding(
                        get: { controller.configText },
                        set: {
                            controller.configText = $0
                            controller.configDirty = true
                        }
                    ))
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 300)
                    .padding(.vertical, 8)
                    MehoHairline()
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.yaml, .plainText, .data],
            allowsMultipleSelection: false
        ) { handleFileImport($0) }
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
                Text(logFilter.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(MehoTheme.secondary)
                LucideIconView(icon: .chevronDown, size: 11)
                    .foregroundStyle(MehoTheme.secondary)
            }
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "error": return MehoTheme.crimson
        case "warning": return MehoTheme.amber
        case "info": return MehoTheme.accent
        default: return MehoTheme.secondary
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
