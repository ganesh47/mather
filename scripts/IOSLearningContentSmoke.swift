import Foundation

@main
struct IOSLearningContentSmoke {
    enum Failure: Error { case check(String) }
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundled = IOSLearningCatalog.bundled
        try bundled.validate()
        let update = IOSLearningCatalog(schemaVersion: 1, contentVersion: bundled.contentVersion + 1,
            decks: bundled.decks, threads: bundled.threads, assets: [])
        let manifest = try JSONEncoder().encode(update)
        let store = ContentSigningTestSupport.iosStore(root: root, fetch: { _, _ in manifest })
        let feed = URL(string: "https://example.com/ios/release.json")!
        await store.refresh(from: feed, canActivate: { false })
        guard store.catalog == bundled, store.lastRefreshError == nil else { throw Failure.check("Deferred update failed") }
        store.activatePending()
        guard store.catalog == update else { throw Failure.check("Signed update did not activate") }
        let restored = ContentSigningTestSupport.iosStore(root: root, fetch: { _, _ in throw URLError(.notConnectedToInternet) })
        await restored.refresh(from: feed)
        guard restored.catalog == update, restored.lastRefreshError != nil else { throw Failure.check("Offline restore failed") }
        let directory = try String(contentsOf: root.appendingPathComponent("active"), encoding: .utf8)
        try Data("{}".utf8).write(to: root.appendingPathComponent(directory).appendingPathComponent("release.json"))
        guard ContentSigningTestSupport.iosStore(root: root).catalog == bundled else { throw Failure.check("Tampered signature restored") }
        let unsigned = IOSLearningContentStore(root: root.appendingPathComponent("unsigned"), fetch: { _, _ in manifest })
        await unsigned.refresh(from: feed)
        guard unsigned.catalog == bundled, unsigned.lastRefreshError != nil else { throw Failure.check("Unsigned feed accepted") }
        if CommandLine.arguments.count > 1 {
            let value = CommandLine.arguments[1] == "--live"
                ? "https://raw.githubusercontent.com/ganesh47/mather-content/main/ios/release.json" : CommandLine.arguments[1]
            let live = IOSLearningContentStore(root: root.appendingPathComponent("live"))
            await live.refresh(from: URL(string: value)!)
            guard live.lastRefreshError == nil else { throw Failure.check("Signed public feed failed: \(live.lastRefreshError!)") }
        }
        print("PASS: iOS signed/deferred update, offline restore, tampered cache and unsigned feed rejection")
    }
}
