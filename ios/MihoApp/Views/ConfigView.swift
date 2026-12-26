import SwiftUI
import UniformTypeIdentifiers

struct ConfigView: View {
    @ObservedObject var controller: VPNController
    @Environment(\.colorScheme) private var scheme

    @State private var importURLText: String = ""
    @State private var showQuickSetup = false
    @State private var showFileImporter = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                actionsCard
                urlImportCard
                geoDataCard
                yamlEditorCard
            }
            .padding(16)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .background(MihoTheme.canvasBackground(scheme).ignoresSafeArea())
        .navigationTitle("Config")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await controller.saveAndReload() }
                } label: {
                    Text(controller.isConnected ? "Save & Reload" : "Save")
                        .font(.system(size: 14, weight: .semibold))
                }
            }
        }
        .sheet(isPresented: $showQuickSetup) {
            QuickSetupSheet(controller: controller)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.yaml, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            handleFileImport(result)
        }
    }

    private var actionsCard: some View {
        MihoCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Quick Actions")
                    .font(.system(size: 14, weight: .semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    actionButton("VLESS + Headscale", icon: .sparkles, tint: MihoTheme.accent) {
                        showQuickSetup = true
                    }
                    actionButton("Paste YAML", icon: .clipboard, tint: MihoTheme.violet) {
                        if let text = UIPasteboard.general.string, !text.isEmpty {
                            controller.configText = text
                            controller.configDirty = true
                            controller.noticeBanner = "Pasted YAML from clipboard — tap Save to apply"
                        }
                    }
                    actionButton("Import File", icon: .folderOpen, tint: MihoTheme.emerald) {
                        showFileImporter = true
                    }
                }
            }
        }
    }

    private func actionButton(_ title: String, icon: MihoIcon, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                LucideIconView(icon: icon, size: 15)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(tint.opacity(scheme == .dark ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: MihoTheme.pillRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var urlImportCard: some View {
        MihoCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Import Mihomo YAML from URL")
                    .font(.system(size: 14, weight: .semibold))
                Text("Works with local LAN YAML servers (e.g. clash_qr_server) or private HTTPS subscriptions.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("http://192.168.1.x:8765/config.yaml", text: $importURLText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .padding(10)
                        .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button {
                        Task { await controller.importConfigFromURL(importURLText) }
                    } label: {
                        if controller.isImportingURL {
                            ProgressView().frame(width: 44, height: 38)
                        } else {
                            LucideIconView(icon: .download, size: 16)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 38)
                                .background(MihoTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.isImportingURL || importURLText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var geoDataCard: some View {
        MihoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("GeoIP / GeoSite Databases")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Downloaded by the main app into App Group so the 50 MB tunnel never OOMs.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await controller.downloadGeoDatabases() }
                    } label: {
                        HStack(spacing: 6) {
                            if controller.isDownloadingGeo {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                LucideIconView(icon: .download, size: 14)
                            }
                            Text(controller.isDownloadingGeo ? "Downloading" : "Update")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(MihoTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .foregroundStyle(MihoTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.isDownloadingGeo)
                }

                HStack(spacing: 16) {
                    geoStatusBadge(name: "geoip.metadb", size: controller.geoIPSize)
                    geoStatusBadge(name: "geosite.dat", size: controller.geoSiteSize)
                }
            }
        }
    }

    private func geoStatusBadge(name: String, size: Int64?) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(size != nil ? MihoTheme.emerald : MihoTheme.amber)
                .frame(width: 7, height: 7)
            Text(size != nil ? "\(name) (\(MihoFormat.bytes(size!)))" : "\(name): missing")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var yamlEditorCard: some View {
        MihoCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("config.yaml")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    if controller.configDirty {
                        Text("Unsaved")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MihoTheme.amber)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(MihoTheme.amber.opacity(0.16), in: Capsule())
                    }
                    Spacer()
                    Text("\(controller.configText.split(separator: "\n", omittingEmptySubsequences: false).count) lines")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                TextEditor(text: Binding(
                    get: { controller.configText },
                    set: {
                        controller.configText = $0
                        controller.configDirty = true
                    }
                ))
                .font(.system(size: 12.5, design: .monospaced))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(minHeight: 360)
                .padding(8)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                controller.configText = text
                controller.configDirty = true
                controller.noticeBanner = "Imported \(url.lastPathComponent) — tap Save to apply"
            } catch {
                controller.errorBanner = "Read file failed: \(error.localizedDescription)"
            }
        case .failure(let error):
            controller.errorBanner = "File import failed: \(error.localizedDescription)"
        }
    }
}
