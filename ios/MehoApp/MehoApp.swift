import SwiftUI

@main
struct MehoApp: App {
    @StateObject private var controller = VPNController()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                MehoHomeView(controller: controller)
            }
            .tint(MehoTheme.accent)
        }
    }
}
