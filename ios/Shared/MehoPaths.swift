import Foundation

enum MehoPaths {
    static var sharedContainerURL: URL {
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: MehoConstants.appGroupID
        ) {
            return groupURL
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
    }

    static var homeDirURL: URL {
        let url = sharedContainerURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("meho", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var configFileURL: URL {
        homeDirURL.appendingPathComponent("config.yaml", isDirectory: false)
    }

    static var tailscaleDirURL: URL {
        homeDirURL.appendingPathComponent("tailscale", isDirectory: true)
    }

    static var geoIPFileURL: URL {
        homeDirURL.appendingPathComponent("geoip.metadb", isDirectory: false)
    }

    static var geoSiteFileURL: URL {
        homeDirURL.appendingPathComponent("geosite.dat", isDirectory: false)
    }

    static var lastErrorFileURL: URL {
        homeDirURL.appendingPathComponent("last_error.txt", isDirectory: false)
    }

    static var widgetSnapshotFileURL: URL {
        homeDirURL.appendingPathComponent("widget_snapshot.json", isDirectory: false)
    }

    static var planesFileURL: URL {
        homeDirURL.appendingPathComponent("planes.json", isDirectory: false)
    }

    static func fileSize(at url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return nil
        }
        return size.int64Value
    }

    static func saveLastError(_ message: String?) {
        if let message, !message.isEmpty {
            try? message.data(using: .utf8)?.write(to: lastErrorFileURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: lastErrorFileURL)
        }
    }

    static func readLastError() -> String? {
        guard let data = try? Data(contentsOf: lastErrorFileURL),
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return nil
        }
        return text
    }

    static func resetTailscaleState() throws {
        if FileManager.default.fileExists(atPath: tailscaleDirURL.path) {
            try FileManager.default.removeItem(at: tailscaleDirURL)
        }
        try FileManager.default.createDirectory(at: tailscaleDirURL, withIntermediateDirectories: true)
    }
}

enum MehoPlaneStore {
    static func load() -> MehoPlaneState {
        guard let data = try? Data(contentsOf: MehoPaths.planesFileURL),
              let state = try? JSONDecoder().decode(MehoPlaneState.self, from: data) else {
            return MehoPlaneState()
        }
        return state
    }

    static func save(_ state: MehoPlaneState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: MehoPaths.homeDirURL, withIntermediateDirectories: true)
        try? data.write(to: MehoPaths.planesFileURL, options: .atomic)
    }
}
