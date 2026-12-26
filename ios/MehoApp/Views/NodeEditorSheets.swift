import SwiftUI

struct VLESSEditorSheet: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.dismiss) private var dismiss

    @State private var node: EditableVLESSNode
    @State private var uriInput = ""
    @State private var parseError: String?
    private let isEditingExisting: Bool

    private var masksExistingFields: Bool {
        isEditingExisting && privacy.isMasked
    }

    init(controller: VPNController, existing: EditableVLESSNode?) {
        self.controller = controller
        self.isEditingExisting = existing != nil
        _node = State(initialValue: existing ?? EditableVLESSNode(name: "VLESS-Node"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Import from vless:// Link") {
                    TextField("Paste vless://uuid@host:443?security=reality&...", text: $uriInput, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 12.5, design: .monospaced))

                    HStack {
                        Button("Paste & Fill") {
                            if let clip = UIPasteboard.general.string {
                                uriInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                                applyURI()
                            }
                        }
                        Spacer()
                        if !uriInput.isEmpty {
                            Button("Parse") { applyURI() }
                        }
                    }
                    if let parseError {
                        Text(parseError).font(.system(size: 12)).foregroundStyle(MehoTheme.crimson)
                    }
                }

                Section("Server & Identity") {
                    TextField("Node Name", text: $node.name)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if masksExistingFields {
                        maskedFieldRow("Server", value: privacy.host(node.server))
                        maskedFieldRow("Port", value: privacy.port(node.port))
                        maskedFieldRow("UUID", value: privacy.secret(node.uuid))
                    } else {
                        TextField("Server IP or Domain", text: $node.server)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Port", value: $node.port, format: .number)
                            .keyboardType(.numberPad)
                        TextField("UUID", text: $node.uuid)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.system(size: 12.5, design: .monospaced))
                    }
                }

                Section("REALITY / TLS") {
                    Picker("Security", selection: $node.security) {
                        Text("REALITY").tag("reality")
                        Text("TLS").tag("tls")
                        Text("None").tag("none")
                    }
                    .pickerStyle(.segmented)

                    if node.security == "reality" || node.security == "tls" {
                        if masksExistingFields {
                            maskedFieldRow("SNI", value: node.serverName.isEmpty ? "—" : privacy.domain(node.serverName))
                        } else {
                            TextField("SNI (e.g. swdist.apple.com)", text: $node.serverName)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                        TextField("Fingerprint (chrome / safari)", text: $node.fingerprint)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    if node.security == "reality" {
                        if masksExistingFields {
                            maskedFieldRow("Public Key", value: node.publicKey.isEmpty ? "—" : privacy.secret(node.publicKey))
                            maskedFieldRow("Short ID", value: node.shortID.isEmpty ? "—" : privacy.secret(node.shortID))
                        } else {
                            TextField("REALITY Public Key (pbk)", text: $node.publicKey)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .font(.system(size: 12, design: .monospaced))
                            TextField("Short ID (sid)", text: $node.shortID)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .font(.system(size: 12, design: .monospaced))
                        }
                        TextField("Flow (xtls-rprx-vision)", text: $node.flow)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Toggle("X25519MLKEM768 (Xray 26.9+)", isOn: $node.supportMLKEM768)
                    }
                }

                if isEditingExisting, let orig = node.originalName {
                    Section {
                        Button("Delete Node", role: .destructive) {
                            Task {
                                await controller.deleteVLESSNode(named: orig)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditingExisting ? "Edit VLESS Node" : "Add VLESS Node")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    HStack(spacing: 8) {
                        if isEditingExisting {
                            MehoPrivacyToggleButton(compact: true)
                        }
                        Button("Save") {
                            Task {
                                await controller.saveVLESSNode(node)
                                dismiss()
                            }
                        }
                        .disabled(node.name.trimmingCharacters(in: .whitespaces).isEmpty ||
                                  node.server.trimmingCharacters(in: .whitespaces).isEmpty ||
                                  node.uuid.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func applyURI() {
        parseError = nil
        do {
            let parsed = try MehoQuickConfig.parseVLESS(uriInput)
            let prevOrig = node.originalName
            var filled = EditableVLESSNode.fromParsed(parsed)
            filled.originalName = prevOrig
            node = filled
        } catch {
            parseError = error.localizedDescription
        }
    }
}

struct TailscaleEditorSheet: View {
    @ObservedObject var controller: VPNController
    @EnvironmentObject private var privacy: MehoPrivacyStore
    @Environment(\.dismiss) private var dismiss

    @State private var node: EditableTailscaleNode
    @State private var confirmReset = false

    init(controller: VPNController, initial: EditableTailscaleNode) {
        self.controller = controller
        _node = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Control Plane (Headscale / Tailscale)") {
                    if privacy.isMasked && !node.controlURL.isEmpty {
                        maskedFieldRow("Control URL", value: privacy.url(node.controlURL))
                    } else {
                        TextField("Control URL (blank = official, or https://hs.domain:8443)", text: $node.controlURL)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    }
                    SecureField("Pre-auth Key (optional if state already saved)", text: $node.authKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }

                Section("Node & MagicDNS") {
                    TextField("Device Hostname (e.g. pm6-meho)", text: $node.hostname)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if privacy.isMasked && !node.baseDomain.isEmpty {
                        maskedFieldRow("MagicDNS Base", value: privacy.domain(node.baseDomain))
                    } else {
                        TextField("MagicDNS Base Domain (e.g. example.com)", text: $node.baseDomain)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    if privacy.isMasked && !node.exitNode.isEmpty {
                        maskedFieldRow("Exit Node", value: privacy.host(node.exitNode))
                    } else {
                        TextField("Exit Node (optional)", text: $node.exitNode)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Toggle("Accept Subnet Routes", isOn: $node.acceptRoutes)
                }

                Section("Node Identity State") {
                    Button("Reset Saved Tailscale Keys", role: .destructive) {
                        confirmReset = true
                    }
                }
            }
            .navigationTitle("Tailscale / Headscale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    HStack(spacing: 8) {
                        MehoPrivacyToggleButton(compact: true)
                        Button("Save") {
                            Task {
                                await controller.saveTailscaleNode(node)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .confirmationDialog("Reset Tailscale State?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Clear tailscaled.state", role: .destructive) {
                    controller.resetTailscaleState()
                }
            } message: {
                Text("Deletes stored tsnet node identity. Reconnect afterward to re-register.")
            }
        }
    }
}

private func maskedFieldRow(_ label: String, value: String) -> some View {
    HStack {
        Text(label)
            .foregroundStyle(MehoTheme.secondary)
        Spacer(minLength: 12)
        Text(value)
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(MehoTheme.ink)
            .lineLimit(1)
    }
}
