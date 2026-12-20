import AppKit
import Foundation

/// Looks at the newest GitHub release once a day and tells the settings window
/// when a newer version exists. Nothing is sent except the request itself.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    struct Release {
        var version: String
        var page: URL
    }

    @Published private(set) var latest: Release?
    @Published private(set) var dismissedVersion: String?

    private let defaults = UserDefaults.standard
    private static let endpoint = URL(string: "https://api.github.com/repos/KayXDev/Slidge/releases/latest")!
    private static let interval: TimeInterval = 24 * 60 * 60

    /// The release to announce, unless the person already closed its banner.
    var banner: Release? {
        guard let latest, latest.version != dismissedVersion else { return nil }
        return latest
    }

    private init() {
        dismissedVersion = defaults.string(forKey: "dismissedUpdate")
        // Keep the last result, so the banner is there after a restart even when
        // today's check has already happened.
        if let version = defaults.string(forKey: "latestVersion"), let page = defaults.url(forKey: "latestPage") {
            latest = Release(version: version, page: page)
        }
    }

    static var currentVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Test mode: launching with `--fake-update 9.9.9` pretends that version exists,
    /// so the banner can be checked without publishing a release.
    static var fakeVersion: String? {
        guard let i = CommandLine.arguments.firstIndex(of: "--fake-update"), i + 1 < CommandLine.arguments.count else {
            return nil
        }
        return CommandLine.arguments[i + 1]
    }

    /// Checks GitHub, but at most once every 24 hours.
    func checkIfDue() {
        if let fake = Self.fakeVersion {
            dismissedVersion = nil
            latest = Release(version: fake, page: URL(string: "https://github.com/KayXDev/Slidge/releases/latest")!)
            return
        }
        guard let current = Self.currentVersion, current != "0" else { return }
        if let last = defaults.object(forKey: "lastUpdateCheck") as? Date,
           Date().timeIntervalSince(last) < Self.interval {
            return
        }
        Task { await check(current: current) }
    }

    func dismiss() {
        guard let latest else { return }
        dismissedVersion = latest.version
        defaults.set(latest.version, forKey: "dismissedUpdate")
    }

    private func check(current: String) async {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            return
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else { return }

        defaults.set(Date(), forKey: "lastUpdateCheck")
        let version = payload.tagName.hasPrefix("v") ? String(payload.tagName.dropFirst()) : payload.tagName
        if Self.isNewer(version, than: current) {
            latest = Release(version: version, page: payload.htmlURL)
            defaults.set(version, forKey: "latestVersion")
            defaults.set(payload.htmlURL, forKey: "latestPage")
        } else {
            latest = nil
            defaults.removeObject(forKey: "latestVersion")
            defaults.removeObject(forKey: "latestPage")
        }
    }

    /// Compares dotted version numbers, so "1.10.0" is newer than "1.9.0".
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private struct Payload: Decodable {
        var tagName: String
        var htmlURL: URL

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }
}
