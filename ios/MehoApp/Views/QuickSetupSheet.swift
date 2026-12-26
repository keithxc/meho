import SwiftUI

struct QuickSetupSheet: View {
    @ObservedObject var controller: VPNController
    @Environment(\.dismiss) private var dismiss

    @State private var input = QuickSetupInput()
    @State private var localError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("VLESS REALITY / TLS Node") {
                    TextField("vless://uuid@host:443?security=reality&...", text: $input.vlessURI, axis: .vertical)
                        .lineLimit(3...6)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 13, design: .monospaced))

                    Button("Paste from Clipboard") {
                        if let clip = UIPasteboard.general.string {
                            input.vlessURI = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                }

                Section("Tailscale / Self-Hosted Headscale") {
                    Toggle("Enable Embedded Tailscale", isOn: $input.tailscaleEnabled)

                    if input.tailscaleEnabled {
                        TextField("Control URL (blank = official, or https://hs.domain:8443)", text: $input.headscaleControlURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        SecureField("Pre-auth Key (optional; leave blank for browser login)", text: $input.headscaleAuthKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Device Hostname", text: $input.tailscaleHostname)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("MagicDNS Base Domain (e.g. example.com)", text: $input.tailscaleBaseDomain)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Exit Node (optional)", text: $input.exitNode)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Toggle("Accept Subnet Routes", isOn: $input.acceptRoutes)
                    }
                }

                Section("Split Routing") {
                    Toggle("Include GEOIP,CN,DIRECT rule (requires geoip.metadb)", isOn: $input.useGeoIPCN)
                }

                if let localError {
                    Section {
                        Text(localError)
                            .foregroundStyle(MehoTheme.crimson)
                            .font(.system(size: 13))
                    }
                }
            }
            .navigationTitle("VLESS + Headscale Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Generate & Save") {
                        Task {
                            localError = nil
                            let ok = await controller.applyQuickSetup(input)
                            if ok {
                                dismiss()
                            } else {
                                localError = controller.errorBanner
                            }
                        }
                    }
                    .disabled(input.vlessURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                input.useGeoIPCN = controller.geoIPSize != nil
            }
        }
    }
}
