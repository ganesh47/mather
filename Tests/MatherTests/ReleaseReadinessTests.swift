import Foundation
import SwiftData
import Testing
@testable import Mather

@MainActor
struct ReleaseReadinessTests {
    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            StoredKidProfile.self, StoredSessionSummary.self, StoredGameSession.self,
            StoredTelemetryEvent.self, StoredFactRecord.self, StoredGameplayProgressRecord.self,
            StoredGameplayThreadSession.self, StoredRoomQuestStationReference.self
        ])
        return try ModelContext(ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)))
    }

    @Test
    func profileResetRemovesEveryLearningRecordAndPreservesOtherChildren() throws {
        let context = try makeContext()
        for id in ["first", "second"] {
            context.insert(StoredKidProfile(id: id, name: id, emoji: "🦊"))
            context.insert(StoredSessionSummary(from: SessionSummaryDraft(
                sessionId: id, startedAt: .now, endedAt: .now, objectiveTitle: "Make & Break",
                problemsCompleted: 4, firstAttemptAccuracy: 1, transferCorrectCount: 4,
                medianLatencyMs: 1000, nextTargetHint: "Keep playing", exportFileName: "local"
            ), profileId: id))
            context.insert(StoredGameSession(profileId: id, gameName: "Memory", startedAt: .now,
                                             durationSeconds: 10, scoreValue: 3, scoreLabel: "pairs"))
            context.insert(StoredFactRecord(profileId: id, factKey: "1+2", addendA: 1, addendB: 2))
            context.insert(StoredTelemetryEvent(sessionId: id, profileId: id,
                                                event: SliceEvent(type: .sessionStart, payload: [:]), encodedEvent: "{}"))
            context.insert(StoredGameplayProgressRecord(uniqueKey: id, profileId: id, threadId: "shapes",
                                                         entityId: "circle", stageId: "recall"))
            context.insert(StoredGameplayThreadSession(profileId: id, threadId: "shapes", startedAt: .now,
                                                       endedAt: .now, durationSeconds: 10, totalScore: 3, stars: 1))
        }
        try context.save()

        try ProfileLearningDataReset.reset(profileID: "first", in: context)
        try ProfileLearningDataReset.reset(profileID: "first", in: context)

        #expect(try context.fetchCount(FetchDescriptor<StoredKidProfile>()) == 2)
        #expect(try context.fetch(FetchDescriptor<StoredSessionSummary>()).map(\.profileId) == ["second"])
        #expect(try context.fetch(FetchDescriptor<StoredGameSession>()).map(\.profileId) == ["second"])
        #expect(try context.fetch(FetchDescriptor<StoredFactRecord>()).map(\.profileId) == ["second"])
        #expect(try context.fetch(FetchDescriptor<StoredTelemetryEvent>()).map(\.profileId) == ["second"])
        #expect(try context.fetch(FetchDescriptor<StoredGameplayProgressRecord>()).map(\.profileId) == ["second"])
        #expect(try context.fetch(FetchDescriptor<StoredGameplayThreadSession>()).map(\.profileId) == ["second"])
    }

    @Test
    func appModelRefreshesMasteryWhenProfilesChangeAndCancelsDismissedLaunches() throws {
        let suite = "Mather.ReleaseReadiness.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(modelContext: try makeContext(), defaults: defaults)
        let originalID = model.profileStore.activeProfileId
        model.markExplorerLabModeCompleted(laneID: .numbers, mode: .learn)
        model.profileStore.addProfile(name: "Another child", emoji: "🐼")
        #expect(try #require(model.explorerLabMasteryProfile[.numbers]).completedModes.isEmpty)
        model.markExplorerLabReviewedCard(laneID: .geometry, cardID: "circle")
        model.clearActiveProfileLearningData()
        #expect(model.learningDataResetIssue == nil)
        #expect(try #require(model.explorerLabMasteryProfile[.geometry]).reviewedCardIDs.isEmpty)
        model.profileStore.setActiveProfile(id: originalID)
        #expect(try #require(model.explorerLabMasteryProfile[.numbers]).completedModes == [.learn])

        var didLaunch = false
        model.pickProfileThenRun { didLaunch = true }
        model.cancelPendingProfilePick()
        model.confirmProfilePick()
        #expect(!didLaunch)
        #expect(!model.showingProfilePicker)
    }

    @Test
    func sessionIntroductionRespectsMuteAndCanRepeatInNextSession() {
        let speech = SpeechService(configureForPlayback: false)
        speech.speakSessionIntro("Let's play", enabled: false)
        #expect(speech.lastSpokenText == nil)
        speech.resetSession()
        speech.speakSessionIntro("Let's play", enabled: true)
        speech.speakSessionIntro("Duplicate", enabled: true)
        #expect(speech.lastSpokenText == "Let's play")
    }

    @Test
    func privacyManifestShipsInAppBundleWithDeclaredRequiredAPIs() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let apis = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(apis.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" && $0["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"] })
        #expect(apis.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategorySystemBootTime" && $0["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["35F9.1"] })
        #expect(!AppPrivacy.artworkCredits.isEmpty)
        #expect(Set(AppPrivacy.artworkCredits.map(\.id)).count == AppPrivacy.artworkCredits.count)
        #expect(AppPrivacy.artworkCredits.allSatisfy { !$0.creditLine.isEmpty && !$0.license.isEmpty })
    }
}
