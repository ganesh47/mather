import CryptoKit
import Foundation
#if canImport(Mather)
@testable import Mather
#endif

/// Ephemeral test authority, compiled only into tests and standalone smoke tools.
enum ContentSigningTestSupport {
    static let privateKey = Curve25519.Signing.PrivateKey()
    static let keys = ["test": privateKey.publicKey.rawRepresentation]
    static let commit = String(repeating: "a", count: 40)

    static func descriptor(manifest: Data, feed: ContentReleaseTrust.Feed,
                           signingWith signer: Curve25519.Signing.PrivateKey = privateKey,
                           url: URL? = nil) throws -> Data {
        let json = try JSONSerialization.jsonObject(with: manifest) as? [String: Any]
        let release = ContentReleaseTrust.Release(formatVersion: 1, feed: feed,
            contentVersion: json?["contentVersion"] as? Int ?? 1,
            manifestURL: url ?? URL(string: "https://raw.githubusercontent.com/ganesh47/mather-content/\(commit)/\(feed.manifestPath)")!,
            manifestSHA256: SHA256.hash(data: manifest).map { String(format: "%02x", $0) }.joined())
        let payload = try JSONEncoder().encode(release)
        return try JSONEncoder().encode(ContentReleaseTrust.Envelope(keyID: "test", payload: payload,
            signature: signer.signature(for: ContentReleaseTrust.domain + payload)))
    }

    @MainActor static func signedFetch(feed: ContentReleaseTrust.Feed,
        fetch: @escaping @MainActor (URL, Int) async throws -> Data) -> @MainActor (URL, Int) async throws -> Data {
        var manifest: Data?
        return { url, limit in
            if url.host == "raw.githubusercontent.com", url.path.contains(commit), let manifest {
                if url.path.hasSuffix(feed.manifestPath) { return manifest }
            }
            if url.pathExtension == "png" { return try await fetch(url, limit) }
            let bytes = try await fetch(url, ContentReleaseTrust.maximumManifestBytes)
            manifest = bytes
            return try descriptor(manifest: bytes, feed: feed)
        }
    }

    #if !IOS_CONTENT_SMOKE
    @MainActor static func galleryStore(root: URL,
        fetch: (@MainActor (URL, Int) async throws -> Data)? = nil) -> MemoryGalleryContentStore {
        MemoryGalleryContentStore(root: root, trustedKeys: keys,
            fetch: fetch.map { signedFetch(feed: .memoryGallery, fetch: $0) })
    }

    #endif

    #if canImport(Mather) || IOS_CONTENT_SMOKE
    @MainActor static func iosStore(root: URL,
        fetch: (@MainActor (URL, Int) async throws -> Data)? = nil) -> IOSLearningContentStore {
        IOSLearningContentStore(root: root, trustedKeys: keys,
            fetch: fetch.map { signedFetch(feed: .iosLearning, fetch: $0) })
    }
    #endif
}
