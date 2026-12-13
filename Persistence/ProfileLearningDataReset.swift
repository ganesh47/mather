import Foundation
import SwiftData

/// Deletes one child's learning records together, preserving profiles and shared room setup.
@MainActor
enum ProfileLearningDataReset {
    static func reset(profileID: String, in context: ModelContext) throws {
        try context.transaction {
            for row in try context.fetch(FetchDescriptor<StoredSessionSummary>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<StoredGameSession>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<StoredTelemetryEvent>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<StoredFactRecord>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<StoredGameplayProgressRecord>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<StoredGameplayThreadSession>(
                predicate: #Predicate { $0.profileId == profileID }
            )) { context.delete(row) }
        }
    }
}
