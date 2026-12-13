import CryptoKit
import Foundation

/// Authenticate small release descriptors before decoding any remote learning content.
enum ContentReleaseTrust {
    static let domain = Data("Mather.ContentRelease.v1\n".utf8)
    static let maximumDescriptorBytes = 16_384
    static let maximumManifestBytes = 5_000_000
    // Public keys only. Rotate with a reviewed app update; never fetch trust keys from a feed.
    static let productionKeys: [String: Data] = {
        guard let key = Data(base64Encoded: "2UN2uDEEJL3uuT+uqq44yb6y2zxcfcENpJUESqqvTQg=") else { return [:] }
        return ["content-2026-12": key]
    }()

    enum Feed: String, Codable, Sendable {
        case memoryGallery = "memory-gallery"
        case iosLearning = "ios-learning"

        var manifestPath: String {
            switch self {
            case .memoryGallery: "memory-gallery/pack.json"
            case .iosLearning: "ios/catalog.json"
            }
        }
    }

    struct Envelope: Codable {
        let keyID: String
        let payload: Data
        let signature: Data
    }

    struct Release: Codable, Sendable {
        let formatVersion: Int
        let feed: Feed
        let contentVersion: Int
        let manifestURL: URL
        let manifestSHA256: String

        func verifyManifest(_ data: Data) throws {
            guard data.count <= maximumManifestBytes,
                  SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == manifestSHA256 else {
                throw VerificationError.invalidManifest
            }
        }
    }

    enum VerificationError: Error {
        case invalidDescriptor, untrustedSignature, invalidManifest
    }

    static func verify(_ data: Data, feed: Feed, keys: [String: Data] = productionKeys) throws -> Release {
        guard data.count <= maximumDescriptorBytes else { throw VerificationError.invalidDescriptor }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.payload.count <= 4_096, envelope.signature.count == 64,
              let rawKey = keys[envelope.keyID],
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: rawKey),
              key.isValidSignature(envelope.signature, for: domain + envelope.payload) else {
            throw VerificationError.untrustedSignature
        }
        let release = try JSONDecoder().decode(Release.self, from: envelope.payload)
        let url = release.manifestURL
        let parts = url.path.split(separator: "/")
        guard release.formatVersion == 1, release.feed == feed,
              (1...Int(Int32.max)).contains(release.contentVersion),
              release.manifestSHA256.count == 64,
              release.manifestSHA256.allSatisfy({ "0123456789abcdef".contains($0) }),
              url.scheme == "https", url.host == "raw.githubusercontent.com",
              url.port == nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              parts.count == 5, parts[0] == "ganesh47", parts[1] == "mather-content",
              parts[2].count == 40, parts[2].allSatisfy({ "0123456789abcdef".contains($0) }),
              url.absoluteString == "https://raw.githubusercontent.com/ganesh47/mather-content/\(parts[2])/\(feed.manifestPath)" else {
            throw VerificationError.invalidDescriptor
        }
        return release
    }
}
