import AppKit

@main
@MainActor
enum SlidgeApp {
    // NSApplication does not retain its delegate.
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
