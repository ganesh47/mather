import Foundation

enum AppPrivacy {
    struct ArtworkCredit: Decodable, Identifiable, Sendable {
        let assetName: String
        let creditLine: String
        let license: String
        let sourceUrl: String
        var id: String { assetName }
    }

    static let artworkCredits: [ArtworkCredit] = {
        guard let url = Bundle.main.url(forResource: "attribution", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let credits = try? JSONDecoder().decode([ArtworkCredit].self, from: data) else { return [] }
        return credits.sorted { $0.assetName < $1.assetName }
    }()

    static let policyURL = URL(string: "https://ganesh47.github.io/mather/privacy.html")!
    static let supportURL = URL(string: "https://github.com/ganesh47/mather/issues")!
    static let updatedDate = "December 12, 2026"

    struct Section: Identifiable {
        let title: String
        let detail: String
        var id: String { title }
    }

    static var sections: [Section] {
        var sections = [
            Section(title: "Private by design", detail: "Mather has no accounts, advertising, cross-app tracking, public leaderboards, or third-party analytics. Mather does not upload child profiles, learning progress, or gameplay telemetry."),
            Section(title: "Saved on this device", detail: "Nicknames, chosen avatars, learning progress, scores, review schedules, and gameplay events stay in app storage. Apple device backups may include app data. Deleting the app removes its local data; restoring a backup may restore that data.")
        ]
        sections.append(Section(title: "Learning content updates", detail: "Mather checks GitHub-hosted feeds for learning content and picture updates over HTTPS. These requests download content and do not include child profiles, progress, or gameplay events. GitHub receives ordinary connection information such as the device's IP address. Bundled games work without a connection."))
        #if os(tvOS)
        sections.append(Section(title: "Apple TV progress", detail: "Game passports and downloaded content stay on this Apple TV. This edition does not use the camera, microphone, or location, and does not share progress with the iPhone or iPad app."))
        #else
        sections.append(Section(title: "Optional sensors", detail: "Motion supports tilt and step games. Microphone access supports optional clap detection and sound-level play; raw audio is not saved or sent anywhere. Room Quest can use the camera and location to recognize places. Saved station photos and place references stay on the device. Permission can be declined, and activities offer touch or manual alternatives."))
        sections.append(Section(title: "Smart descriptions", detail: "On supported devices, Apple Intelligence can simplify a bundled card description on the device. Only Mather's card text is provided to the model. Mather does not save or upload prompts or generated descriptions. Curated descriptions remain available when Apple Intelligence is unavailable or disabled."))
        sections.append(Section(title: "Parent controls and deletion", detail: "Settings lets a parent control audio, haptics, motion, smart descriptions, and optional clap reactions. The confirmed Clear session history action removes the selected child's learning records, review schedules, mastery, quest checkpoints, reports, and companion assignments. Other profiles and shared Room Quest station setup are preserved. Anonymous consumed mission receipts remain."))
        #endif
        sections.append(Section(title: "Apple diagnostics", detail: "Apple may process crash diagnostics or TestFlight feedback under its own privacy practices. Do not include child names, photos, exact locations, or other private information in public bug reports."))
        return sections
    }

    static func versionDescription(in bundle: Bundle = .main) -> String {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown"
        return "Version \(version) (\(build))"
    }
}
