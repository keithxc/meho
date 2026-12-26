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
    @Environment(\.mehoMetrics) private var metrics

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
            // Live logs hairline section (icon actions avoid wrapping on iPhone / Duo)
            MehoSectionHeader("LIVE LOGS", subtitle: "\(filteredLogs.count)") {
                HStack(spacing: 2) {
                    logLevelPicker

                    Button {
                        let dump = filteredLogs.map {
                            "[\($0.timestamp)] [\($0.level.uppercased())] \(privacy.text($0.message))"
                        }.joined(separator: "\n")
                        UIPasteboard.general.string = dump
                        controller.noticeBanner = privacy.isMasked
                            ? "Copied \(filteredLogs.count) redacted log lines"
                            : "Copied \(filteredLogs.count) log lines"
                    } label: {
                        LucideIconView(icon: .copy, size: 13.5)
                            .foregroundStyle(MehoTheme.secondary)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy Logs")

                    Button {
                        Task { await controller.clearLogs() }
                    } label: {
                        LucideIconView(icon: .trash2, size: 13.5)
                            .foregroundStyle(MehoTheme.secondary)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear Logs")

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { logsExpanded.toggle() }
                    } label: {
                        LucideIconView(icon: logsExpanded ? .chevronUp : .chevronDown, size: 14)
                            .foregroundStyle(MehoTheme.accent)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(logsExpanded ? "Collapse Logs" : "Expand Logs")
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) { logsExpanded.toggle() }
            }
            MehoHairline()

            if logsExpanded {
                TextField("Filter logs (Tailscale, DNS, VLESS...)", text: $logQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 12))
                    .padding(.vertical, 6)
                MehoHairline()
            }

            let previewSlice = Array(filteredLogs.prefix(logsExpanded ? 80 : 4))
            if previewSlice.isEmpty {
                Text(controller.isConnected ? "No log entries match filter." : "Connect VPN to stream live Mihomo & Tailscale logs.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(MehoTheme.secondary)
                    .padding(.vertical, 7)
            } else if logsExpanded {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(previewSlice) { entry in
                            logEntryRow(entry, singleLine: false)
                        }
                    }
                    .padding(.vertical, 5)
                }
                .frame(maxHeight: 280)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(previewSlice) { entry in
                        logEntryRow(entry, singleLine: true)
                    }
                }
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.16)) { logsExpanded = true }
                }
            }
            MehoHairline()

            // Advanced YAML / URL Import collapsible section
            let lineCount = controller.configText.split(separator: "\n", omittingEmptySubsequences: false).count
            MehoSectionHeader(
                "RAW YAML",
                subtitle: controller.configDirty ? "Unsaved" : (metrics.isCompactWidth ? "\(lineCount)L" : "\(lineCount) lines")
            ) {
                HStack(spacing: 2) {
                    if configExpanded {
                        if privacy.isMasked {
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) { privacy.reveal() }
                            } label: {
                                LucideIconView(icon: .eye, size: 14)
                                    .foregroundStyle(MehoTheme.accent)
                                    .frame(width: 26, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Reveal to Edit YAML")
                        } else {
                            Button {
                                Task { await controller.saveAndReload() }
                            } label: {
                                LucideIconView(icon: .save, size: 14)
                                    .foregroundStyle(MehoTheme.accent)
                                    .frame(width: 26, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(controller.isConnected ? "Save and Reload YAML" : "Save YAML")
                        }
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { configExpanded.toggle() }
                    } label: {
                        LucideIconView(icon: configExpanded ? .chevronUp : .chevronDown, size: 14)
                            .foregroundStyle(MehoTheme.secondary)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(configExpanded ? "Hide YAML" : "Show YAML")
                }
            }
            MehoHairline()

            if configExpanded {
                if privacy.isMasked {
                    HStack(spacing: 8) {
                        LucideIconView(icon: .eyeOff, size: 14)
                            .foregroundStyle(MehoTheme.secondary)
                        Text("IPs, domains, ports & keys masked · tap eye to edit")
                            .font(.system(size: 12))
                            .foregroundStyle(MehoTheme.secondary)
                            .lineLimit(2)
                        Spacer()
                    }
                    .padding(.vertical, 10)
                    MehoHairline()

                    ScrollView {
                        Text(privacy.yaml(controller.configText))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(MehoTheme.ink.opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                    }
                    .frame(minHeight: 220, maxHeight: 340)
                    MehoHairline()
                } else {
                    HStack(spacing: 6) {
                        TextField("Subscription / clash_qr_server URL", text: $importURLText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.system(size: 13))
                            .padding(.vertical, 11)

                        Button {
                            Task { await controller.importConfigFromURL(importURLText) }
                        } label: {
                            Group {
                                if controller.isImportingURL {
                                    ProgressView().scaleEffect(0.68)
                                } else {
                                    LucideIconView(icon: .download, size: 15.5)
                                        .foregroundStyle(importURLText.trimmingCharacters(in: .whitespaces).isEmpty
                                                         ? MehoTheme.secondary.opacity(0.35)
                                                         : MehoTheme.accent)
                                }
                            }
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(controller.isImportingURL || importURLText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Fetch YAML from URL")

                        Button {
                            if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                controller.configText = clip
                                controller.configDirty = true
                                controller.syncParsedConfigState()
                                controller.noticeBanner = "Pasted YAML — tap Save to apply"
                            }
                        } label: {
                            LucideIconView(icon: .clipboard, size: 15)
                                .foregroundStyle(MehoTheme.secondary)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Paste YAML from Clipboard")

                        Button { showFileImporter = true } label: {
                            LucideIconView(icon: .folderOpen, size: 15)
                                .foregroundStyle(MehoTheme.secondary)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Import YAML File")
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
                    .frame(minHeight: 280)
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
            HStack(spacing: 3) {
                LucideIconView(icon: .listFilter, size: 13)
                    .foregroundStyle(logFilter == .all ? MehoTheme.secondary : MehoTheme.accent)
                if !metrics.isUltraCompact {
                    Text(logFilter.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(logFilter == .all ? MehoTheme.secondary : MehoTheme.accent)
                        .fixedSize()
                }
            }
            .frame(minHeight: 24)
            .padding(.horizontal, 3)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Log Level Filter: \(logFilter.title)")
    }

    private func logEntryRow(_ entry: LogEntry, singleLine: Bool) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Text(entry.timestamp)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MehoTheme.secondary)
                .fixedSize()
            Text(entry.level.prefix(4).uppercased())
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(levelColor(entry.level))
                .frame(width: 28, alignment: .leading)
            Text(privacy.text(entry.message))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(MehoTheme.ink.opacity(0.88))
                .lineLimit(singleLine ? 1 : nil)
                .truncationMode(.tail)
                .textSelection(.enabled)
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
