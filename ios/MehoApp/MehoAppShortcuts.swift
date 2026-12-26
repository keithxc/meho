import AppIntents

struct MehoAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleMehoVPNIntent(),
            phrases: [
                "Toggle \(.applicationName)",
                "Toggle \(.applicationName) VPN",
                "Switch \(.applicationName) VPN",
            ],
            shortTitle: "Toggle Meho",
            systemImageName: "power"
        )
        AppShortcut(
            intent: CycleMehoModeIntent(),
            phrases: [
                "Switch \(.applicationName) mode",
                "Cycle \(.applicationName) routing mode",
            ],
            shortTitle: "Switch Mode",
            systemImageName: "slider.horizontal.3"
        )
    }
}
