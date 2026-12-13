import CryptoKit
import Foundation
import Testing
@testable import Mather

@Suite("Authenticated content releases")
struct SignedContentReleaseTests {
    private var manifest: Data { Data("{\"schemaVersion\":1,\"contentVersion\":4}".utf8) }

    @Test(arguments: [ContentReleaseTrust.Feed.memoryGallery, .iosLearning])
    @MainActor func cacheSymlinksCannotRestoreFilesOutsideTheirContentRoot(feed: ContentReleaseTrust.Feed) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceRoot = directory.appendingPathComponent("source")
        let restoreRoot = directory.appendingPathComponent("restore")
        let url = URL(string: "https://example.com/release.json")!
        if feed == .memoryGallery {
            let baseline = MemoryGalleryContentPack.bundled
            let candidate = MemoryGalleryContentPack(schemaVersion: 1, contentVersion: baseline.contentVersion + 1, decks: baseline.decks, assets: [])
            let data = try JSONEncoder().encode(candidate)
            let store = ContentSigningTestSupport.galleryStore(root: sourceRoot, fetch: { _, _ in data })
            await store.refresh(from: url)
            #expect(store.pack == candidate)
            try makeExternalCacheLink(source: sourceRoot, restore: restoreRoot)
            #expect(ContentSigningTestSupport.galleryStore(root: restoreRoot).pack == baseline)
        } else {
            let baseline = IOSLearningCatalog.bundled
            let candidate = IOSLearningCatalog(schemaVersion: 1, contentVersion: baseline.contentVersion + 1, decks: baseline.decks, threads: baseline.threads, assets: [])
            let data = try JSONEncoder().encode(candidate)
            let store = ContentSigningTestSupport.iosStore(root: sourceRoot, fetch: { _, _ in data })
            await store.refresh(from: url)
            #expect(store.catalog == candidate)
            try makeExternalCacheLink(source: sourceRoot, restore: restoreRoot)
            #expect(ContentSigningTestSupport.iosStore(root: restoreRoot).catalog == baseline)
        }
    }

    private func makeExternalCacheLink(source: URL, restore: URL) throws {
        let id = try String(contentsOf: source.appendingPathComponent("active"), encoding: .utf8)
        try FileManager.default.createDirectory(at: restore, withIntermediateDirectories: true)
        try Data(id.utf8).write(to: restore.appendingPathComponent("active"))
        try FileManager.default.createSymbolicLink(at: restore.appendingPathComponent(id), withDestinationURL: source.appendingPathComponent(id))
    }

    @Test func legacyActivitySnapshotsCannotBypassTheNewContentTrustPolicy() throws {
        let thread = GameplaySampleThreads.countries
        let round = SpacedRepetitionScheduler.makeRound(thread: thread, stage: thread.stages[0], seed: 42)
        let current = GameplayThreadCheckpoint(navigation: GameplayStageNavigationState(), round: round,
            stageState: nil, attempts: [], introductionIndex: 0, introductionFinished: false,
            sessionID: "migration-test", threadSnapshot: thread, contentVersion: 3, assetURLs: [:])
        let data = try JSONEncoder().encode(current)
        #expect(try JSONDecoder().decode(GameplayThreadCheckpoint.self, from: data).matches(thread: thread))
        var oldJSON = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        oldJSON.removeValue(forKey: "contentTrustEpoch")
        let legacy = try JSONDecoder().decode(GameplayThreadCheckpoint.self,
            from: JSONSerialization.data(withJSONObject: oldJSON))
        #expect(legacy.contentTrustEpoch == nil)
        #expect(!legacy.matches(thread: thread))
        #expect(legacy.attempts == current.attempts)
        var revoked = current
        revoked.contentTrustEpoch = 0
        #expect(!revoked.matches(thread: thread))
    }

    @Test func verifiesOfflinePythonPublisherSignatureWithPinnedProductionKey() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Fixtures/signed-gallery-release-v3.json")
        let release = try ContentReleaseTrust.verify(Data(contentsOf: fixture), feed: .memoryGallery)
        #expect(release.contentVersion == 3)
        #expect(release.manifestURL.path.contains("c5173e39e635df3072081ffa8a3efcede9d49147"))
    }

    @Test func acceptsExactSignedBytesAndRejectsTamperedManifest() throws {
        for feed in [ContentReleaseTrust.Feed.memoryGallery, .iosLearning] {
            let data = try ContentSigningTestSupport.descriptor(manifest: manifest, feed: feed)
            let release = try ContentReleaseTrust.verify(data, feed: feed, keys: ContentSigningTestSupport.keys)
            try release.verifyManifest(manifest)
            #expect(throws: (any Error).self) { try release.verifyManifest(manifest + Data(" ".utf8)) }
            #expect(throws: (any Error).self) { try ContentReleaseTrust.verify(data, feed: feed, keys: [:]) }
        }
    }

    @Test func rejectsForgedSignaturesPayloadChangesAndCrossFeedReplay() throws {
        let data = try ContentSigningTestSupport.descriptor(manifest: manifest, feed: .memoryGallery)
        let envelope = try JSONDecoder().decode(ContentReleaseTrust.Envelope.self, from: data)
        for changed in [
            ContentReleaseTrust.Envelope(keyID: envelope.keyID, payload: envelope.payload + Data(" ".utf8), signature: envelope.signature),
            .init(keyID: envelope.keyID, payload: envelope.payload, signature: Data(repeating: 0, count: 64)),
            .init(keyID: "unknown", payload: envelope.payload, signature: envelope.signature)
        ] {
            #expect(throws: (any Error).self) {
                try ContentReleaseTrust.verify(JSONEncoder().encode(changed), feed: .memoryGallery, keys: ContentSigningTestSupport.keys)
            }
        }
        #expect(throws: (any Error).self) { try ContentReleaseTrust.verify(data, feed: .iosLearning, keys: ContentSigningTestSupport.keys) }
        let forged = try ContentSigningTestSupport.descriptor(manifest: manifest, feed: .memoryGallery, signingWith: Curve25519.Signing.PrivateKey())
        #expect(throws: (any Error).self) { try ContentReleaseTrust.verify(forged, feed: .memoryGallery, keys: ContentSigningTestSupport.keys) }
    }

    @Test func rejectsEvenSignedMutableForeignAndCredentialBearingURLs() throws {
        for url in ["https://raw.githubusercontent.com/ganesh47/mather-content/main/memory-gallery/pack.json",
                    "https://evil.example/pack.json",
                    "https://user@raw.githubusercontent.com/ganesh47/mather-content/\(ContentSigningTestSupport.commit)/memory-gallery/pack.json",
                    "https://raw.githubusercontent.com/ganesh47/mather-content/\(ContentSigningTestSupport.commit)/ios/catalog.json"] {
            let data = try ContentSigningTestSupport.descriptor(manifest: manifest, feed: .memoryGallery, url: URL(string: url)!)
            #expect(throws: (any Error).self) { try ContentReleaseTrust.verify(data, feed: .memoryGallery, keys: ContentSigningTestSupport.keys) }
        }
    }

    @Test func malformedAndOversizedDescriptorsNeverVerify() {
        var generator: UInt64 = 0x4d6174686572
        for length in 0..<256 {
            let bytes = (0..<length).map { _ -> UInt8 in
                generator = generator &* 6364136223846793005 &+ 1
                return UInt8(truncatingIfNeeded: generator >> 24)
            }
            #expect(throws: (any Error).self) { try ContentReleaseTrust.verify(Data(bytes), feed: .memoryGallery) }
        }
        #expect(throws: (any Error).self) {
            try ContentReleaseTrust.verify(Data(repeating: 32, count: 16_385), feed: .memoryGallery)
        }
    }

    @Test @MainActor func unsignedFeedIsRejectedAndUnsignedLegacyCacheCannotRestore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let baseline = MemoryGalleryContentPack.bundled
        let update = MemoryGalleryContentPack(schemaVersion: 1, contentVersion: baseline.contentVersion + 1, decks: baseline.decks, assets: [])
        let bytes = try JSONEncoder().encode(update)
        let directory = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try bytes.write(to: directory.appendingPathComponent("pack.json"))
        try Data(directory.lastPathComponent.utf8).write(to: root.appendingPathComponent("active"))
        let store = MemoryGalleryContentStore(root: root, fetch: { _, _ in bytes })
        #expect(store.pack == baseline)
        await store.refresh(from: URL(string: "https://example.com/release.json")!)
        #expect(store.pack == baseline)
        #expect(store.lastRefreshError != nil)
    }
}
