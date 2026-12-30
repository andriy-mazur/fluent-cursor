import Foundation
import CryptoKit

// Identify the arrangement independently of desktop origin, display enumeration,
// logical resolution and transient Core Graphics display IDs.
struct Arrangement {
    struct Device: Encodable {
        let name: String
        let identity: String
        let rotation: Int
    }
    let screens: [Screen]
    let devices: [Device]

    func filename() throws -> String {
        guard Set(devices.map(\.name)).count == screens.count,
              devices.count == screens.count,
              Set(devices.map(\.name)) == Set(screens.map { $0.0 }) else {
            throw Failure("Display snapshot is incomplete or ambiguous")
        }
        struct Key: Encodable {
            var devices: [Device]
            var borders: [[String]]
        }
        let borders = suggestedLinks(screens).map {
            [$0.left, $0.right, $0.vertical ? "vertical" : "horizontal"]
        }.sorted { $0.lexicographicallyPrecedes($1) }
        let key = Key(devices: devices.sorted { $0.name < $1.name }, borders: borders)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let hash = SHA256.hash(data: try encoder.encode(key)).prefix(12)
            .map { String(format: "%02x", $0) }.joined()
        return "\(screens.count) displays - \(hash).json"
    }
}

final class Profiles {
    struct Selection {
        let url: URL
        let config: Config
        var menuTitle: String {
            guard let name = config.profileName else { return "Fluent Cursor" }
            return "Fluent Cursor · " + String(name.prefix(28)) + (name.count > 28 ? "…" : "")
        }
    }

    let folder: URL
    let seed: URL?
    private var previous: Selection?

    init(seed: URL?, folder: URL? = nil) {
        self.seed = seed
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory,
            in: .userDomainMask)[0].appendingPathComponent("Fluent Cursor/Profiles", isDirectory: true)
    }

    static func freshSetup() -> Profiles {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("FluentCursor-" + UUID().uuidString, isDirectory: true)
        return Profiles(seed: nil, folder: folder)
    }

    func select(_ arrangement: Arrangement) throws -> Selection? {
        let screens = arrangement.screens
        guard screens.count > 1 else { return nil }
        let links = suggestedLinks(screens)
        guard !links.isEmpty else { return nil }
        let url = folder.appendingPathComponent(try arrangement.filename())
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            // Bootstrap a new combination only once. Never overwrite an existing
            // calibration, including one that cannot currently be decoded.
            var candidates = previous?.config.links ?? []
            if let seed, fm.fileExists(atPath: seed.path) {
                candidates += try JSONDecoder().decode(Config.self, from: Data(contentsOf: seed)).links
            }
            let initial = Config(links: links.map { pair in
                candidates.first { $0.left == pair.left && $0.right == pair.right &&
                    $0.vertical == pair.vertical } ?? pair
            })
            _ = try Layout(config: initial, screens: screens)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(initial) + Data([10])
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            // Publish a complete file without replacing a concurrently saved profile.
            let temp = folder.appendingPathComponent(".\(UUID().uuidString).tmp")
            try data.write(to: temp, options: .withoutOverwriting)
            defer { try? fm.removeItem(at: temp) }
            do { try fm.linkItem(at: temp, to: url) }
            catch { if !fm.fileExists(atPath: url.path) { throw error } }
        }
        let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
        _ = try Layout(config: config, screens: screens)
        let selected = Selection(url: url, config: config)
        previous = selected
        return selected
    }
}
