import Foundation
import Testing
@testable import Mather

private final class InMemoryMasteryDefaults: ExplorerLabMasteryKeyValueStore {
    var values: [String: Data] = [:]

    func data(forKey defaultName: String) -> Data? {
        values[defaultName]
    }

    func set(_ value: Data?, forKey defaultName: String) {
        values[defaultName] = value
    }

    func removeObject(forKey defaultName: String) {
        values.removeValue(forKey: defaultName)
    }
}

struct ExplorerLabMasteryStoreTests {
    @Test
    func changingProfilesKeepsMasterySeparateAcrossRelaunchAndReset() throws {
        let storage = InMemoryMasteryDefaults()
        var activeID = "default-profile"
        let store = ExplorerLabMasteryStore(storage: storage, activeProfileIdProvider: { activeID })
        store.markCompleted(laneID: .numbers, mode: .learn)

        activeID = "second-child"
        #expect(try #require(store.load()[.numbers]).completedModes.isEmpty)
        store.markReviewedCard(laneID: .numbers, cardID: "number-card")

        let reloaded = ExplorerLabMasteryStore(storage: storage, activeProfileIdProvider: { activeID })
        #expect(try #require(reloaded.load()[.numbers]).reviewedCardIDs == ["number-card"])
        reloaded.reset()
        #expect(try #require(store.load()[.numbers]).reviewedCardIDs.isEmpty)

        activeID = "default-profile"
        #expect(try #require(store.load()[.numbers]).completedModes == [.learn])
    }

    @Test
    func legacyDeviceMasteryStaysReadableWithoutAttributingItToAChild() throws {
        let storage = InMemoryMasteryDefaults()
        var legacy = ExplorerLabMasteryProfile.emptyExplorerProfile()
        legacy.updateLane(.geometry) { $0.markCompleted(.explore) }
        storage.set(try JSONEncoder().encode(legacy), forKey: ExplorerLabMasteryStore.legacyDeviceStorageKey)

        let original = ExplorerLabMasteryStore(storage: storage)
        #expect(try #require(original.load()[.geometry]).completedModes.isEmpty)
        #expect(try #require(original.legacyDeviceHistory?[.geometry]).completedModes == [.explore])
        let newChild = ExplorerLabMasteryStore(storage: storage, activeProfileIdProvider: { "new-child" })
        #expect(try #require(newChild.load()[.geometry]).completedModes.isEmpty)
    }

    @Test
    func missingDataLoadsSeededProfile() throws {
        let storage = InMemoryMasteryDefaults()
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")

        let profile = store.load()

        #expect(profile.lanes.keys.count == CapabilityLaneID.allCases.count)
        let numbers = try #require(profile[.numbers])
        #expect(numbers.conceptConfidence["number-bond"] == .introduced)
    }

    @Test
    func savedProfileRoundTripsMasteryState() throws {
        let storage = InMemoryMasteryDefaults()
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")
        var profile = ExplorerLabMasteryProfile.emptyExplorerProfile()
        var numbers = try #require(profile[.numbers])
        numbers.markCompleted(.learn)
        numbers.markReviewedCard(id: "numbers-number-bond-five-and-five")
        numbers.setConfidence(.mastered, for: "number-bond")
        profile[.numbers] = numbers

        try store.save(profile)
        let reloaded = store.load()

        let reloadedNumbers = try #require(reloaded[.numbers])
        #expect(reloadedNumbers.completedModes == [.learn])
        #expect(reloadedNumbers.reviewedCardIDs == ["numbers-number-bond-five-and-five"])
        #expect(reloadedNumbers.conceptConfidence["number-bond"] == .mastered)
    }

    @Test
    func mutationHelpersPersistLaneMasteryUpdates() throws {
        let storage = InMemoryMasteryDefaults()
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")

        store.markCompleted(laneID: .numbers, mode: .learn)
        store.markReviewedCard(laneID: .numbers, cardID: "numbers-number-bond-five-and-five")
        store.setConfidence(.steady, for: "number-bond", laneID: .numbers)

        let numbers = try #require(store.load()[.numbers])
        #expect(numbers.completedModes == [.learn])
        #expect(numbers.reviewedCardIDs == ["numbers-number-bond-five-and-five"])
        #expect(numbers.conceptConfidence["number-bond"] == .steady)
    }

    @Test
    func mutationHelpersIgnoreModesOutsideLane() throws {
        let storage = InMemoryMasteryDefaults()
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")

        store.markCompleted(laneID: .physics, mode: .timed)

        let physics = try #require(store.load()[.physics])
        #expect(physics.completedModes.isEmpty)
    }

    @Test
    func corruptDataFallsBackToSeededProfile() throws {
        let storage = InMemoryMasteryDefaults()
        storage.set(Data("not json".utf8), forKey: "test.mastery")
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")

        let profile = store.load()

        #expect(profile.lanes.keys.count == CapabilityLaneID.allCases.count)
    }

    @Test
    func resetRemovesSavedProfile() throws {
        let storage = InMemoryMasteryDefaults()
        let store = ExplorerLabMasteryStore(storage: storage, storageKey: "test.mastery")
        try store.save(.emptyExplorerProfile())

        store.reset()

        #expect(storage.values["test.mastery"] == nil)
    }
}
