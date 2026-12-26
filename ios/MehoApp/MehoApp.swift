import SwiftUI

@main
struct MehoApp: App {
    @StateObject private var controller = VPNController()
    @StateObject private var privacy = MehoPrivacyStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                MehoHomeView(controller: controller)
            }
            .environmentObject(privacy)
            .tint(MehoTheme.accent)
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    privacy.hide()
                }
            }
        }
    }
}
