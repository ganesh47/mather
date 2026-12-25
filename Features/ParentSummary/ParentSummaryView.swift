import Observation
import SwiftUI
import SwiftData

private struct ParentObservationPresentation: Identifiable {
    let profileID: String
    var id: String { profileID }
}

private struct ParentCompanionPresentation: Identifiable {
    let profileID: String
    let name: String
    var id: String { profileID }
}

struct ParentSummaryView: View {
    @Bindable var appModel: AppModel
    let summaries: [StoredSessionSummary]
    let gameSessions: [StoredGameSession]
    let profiles: [StoredKidProfile]
    @Query(sort: \StoredGameplayThreadSession.startedAt, order: .reverse) private var allLearningSessions: [StoredGameplayThreadSession]
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var observationStore = ParentOffscreenObservationStore()
    @State private var observationPresentation: ParentObservationPresentation?
    @State private var observationQuest = LearningQuestID.numbers
    @State private var observationOutcome = ParentOffscreenOutcome.notYet
    @State private var observationError: String?
    @State private var companionPresentation: ParentCompanionPresentation?

    var body: some View {
        let overview = ParentSummaryOverview.make(summaries: summaries, gameSessions: gameSessions)
        let digest = appModel.telemetryWriter.digest(from: overview.validMakeBreakSummaries)
        let history = ParentSummaryHistoryRow.timeline(
            profileID: appModel.profileStore.activeProfileId, summaries: summaries,
            gameSessions: gameSessions, learningSessions: selectedLearningSessions
        )
        let recentRows = Array(history.prefix(5))
        let trendPoints = ParentSummaryTrendPoint.recentPoints(from: overview.validMakeBreakSummaries, limit: 6)
        let explorerLabSummary = ParentSummaryExplorerLabSummary.make(profile: appModel.explorerLabMasteryProfile)

        ZStack {
            MatherTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    CardSurface {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Parent Summary · \(appModel.profileStore.profiles.first(where: { $0.id == appModel.profileStore.activeProfileId })?.name ?? "Child")")
                                .font(.largeTitle.weight(.black))
                            Text(overview.hasValidMakeBreakProgress ? digest.objectiveTitle : (selectedLearningSessions.isEmpty ? overview.headerSubtitle : "Learning history"))
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(MatherTheme.cardSubtitle)

                            parentActionButtons
                        }
                    }

                    learningEvidenceCard
                    if appModel.explorerLabMasteryStore.legacyDeviceHistory != nil { legacyDeviceActivityCard }

                    if history.isEmpty {
                        CardSurface {
                            VStack(spacing: 12) {
                                Image(systemName: "chart.bar.xaxis")
                                    .font(.system(size: 44))
                                    .foregroundStyle(MatherTheme.accent)
                                Text("No sessions yet")
                                    .font(.title3.weight(.bold))
                                Text("Complete a session with your child and the summary will appear here.")
                                    .font(.subheadline)
                                    .foregroundStyle(MatherTheme.cardSubtitle)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        if !explorerLabSummary.rows.isEmpty {
                            explorerLabProgressCard(summary: explorerLabSummary)
                        }
                    } else {
                        if overview.hasValidMakeBreakProgress {
                            makeBreakScorecard(digest: digest)
                        } else if overview.hasAnyHistory {
                            makeBreakInsufficientProgressCard(hasGameScores: overview.hasGameScores)
                        }

                        if overview.hasGameScores {
                            recentGameScoresCard(scores: overview.gameScores)
                        }

                        if overview.hasValidMakeBreakProgress {
                            recentProgressCard(points: trendPoints)
                        }

                        if ResponsiveLayout.isWide(horizontalSizeClass) {
                            LazyVGrid(
                                columns: ResponsiveLayout.parentSummarySupportingColumns(for: horizontalSizeClass),
                                alignment: .leading,
                                spacing: 16
                            ) {
                                profileOverviewCard(count: history.count)
                                explorerLabProgressCard(summary: explorerLabSummary)
                                if overview.hasValidMakeBreakProgress {
                                    nextTargetCard(digest: digest)
                                }
                            }
                            recentSessionsCard(rows: recentRows, totalCount: history.count)
                        } else {
                            profileOverviewCard(count: history.count)
                            explorerLabProgressCard(summary: explorerLabSummary)
                            recentSessionsCard(rows: recentRows, totalCount: history.count)
                            if overview.hasValidMakeBreakProgress {
                                nextTargetCard(digest: digest)
                            }
                        }
                    }

                    parentSummaryBottomAffordance(hasAnyHistory: !history.isEmpty)
                }
                .padding(ResponsiveLayout.contentPadding(for: horizontalSizeClass))
                .frame(maxWidth: ResponsiveLayout.contentMaxWidth(for: horizontalSizeClass))
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $observationPresentation) { context in observationSheet(profileID: context.profileID) }
        .sheet(item: $companionPresentation) { context in
            LearningCompanionView(profileID: context.profileID, displayName: context.name,
                audioEnabled: appModel.featureFlags.audioEnabled, onClose: { companionPresentation = nil })
        }
    }

    private var selectedLearningSessions: [StoredGameplayThreadSession] {
        allLearningSessions.filter { $0.profileId == appModel.profileStore.activeProfileId }
    }
    private var learningEvidenceCard: some View {
        let attempts = appModel.gameplayProgressStore.allRecords().flatMap { ParentLearningEvidenceSummary.attempts(from: $0.itemAttemptsData) }
        let evidence = ParentLearningEvidenceSummary(attempts: attempts)
        let concepts = ParentLearningConceptEvidence.rows(from: attempts)
        let observations = observationStore.observations(profileID: appModel.profileStore.activeProfileId)
        return CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                Text("Learning through play").font(.title3.bold()).accessibilityIdentifier("parent-summary-learning-evidence")
                Text("A task counts once per session, even after retries. Correct without an app hint does not tell us whether an adult helped.")
                    .font(.subheadline).foregroundStyle(MatherTheme.cardSubtitle)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: 12) {
                    evidenceTile("\(evidence.exposures)", "Explorations")
                    evidenceTile("\(evidence.independent)/\(evidence.tasksAttempted)", "Correct, no app hint")
                    evidenceTile("\(evidence.supported)/\(evidence.tasksAttempted)", "Correct, app support")
                    evidenceTile("\(evidence.independentTransfers)/\(evidence.freshProbes)", "Fresh probes, no app hint")
                }
                Text("Adult help: unknown for app play unless explicitly reported. Fresh means a previously unused item in a different context or representation.")
                    .font(.caption).foregroundStyle(MatherTheme.cardSubtitle)
                if evidence.unverifiedTransfers > 0 {
                    Text("\(evidence.unverifiedTransfers) earlier transfer tasks have no freshness metadata; they are kept as history.")
                        .font(.caption).foregroundStyle(MatherTheme.cardSubtitle)
                }
                ForEach(concepts.prefix(4)) { row in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(row.title).font(.headline)
                        Text("Latest attempt: \(row.latestDate.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(MatherTheme.cardSubtitle)
                        Text("\(row.summary.independent)/\(row.summary.tasksAttempted) tasks correct without an app hint · \(row.summary.supported)/\(row.summary.tasksAttempted) with app support")
                            .font(.subheadline).foregroundStyle(MatherTheme.cardSubtitle)
                        Text("New context: \(row.summary.independentTransfers)/\(row.summary.freshProbes) fresh probes correct without an app hint")
                            .font(.subheadline).foregroundStyle(MatherTheme.cardSubtitle)
                        if let quest = row.questID {
                            Text("Try next: \(quest.offscreenPrompt)").font(.subheadline).foregroundStyle(MatherTheme.ink)
                        } else {
                            Text("Try next: revisit this idea using different objects, then ask for a prediction before giving a hint.")
                                .font(.subheadline).foregroundStyle(MatherTheme.ink)
                        }
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(MatherTheme.panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                }
                Text("Next app quest: \(appModel.nextLearningQuestLabel)").font(.headline).foregroundStyle(MatherTheme.accent)
                if concepts.isEmpty {
                    Text("Offscreen idea: \(LearningQuestID.numbers.offscreenPrompt)").font(.subheadline).foregroundStyle(MatherTheme.ink)
                }
                Button {
                    observationQuest = concepts.first?.questID ?? .numbers
                    observationOutcome = .notYet
                    observationError = nil
                    observationPresentation = ParentObservationPresentation(profileID: appModel.profileStore.activeProfileId)
                } label: { Label("Add an offscreen observation (optional)", systemImage: "plus.bubble.fill").frame(maxWidth: .infinity, minHeight: 80) }
                    .buttonStyle(.bordered).accessibilityIdentifier("parent-observation-add")
                Text("Parent reports are saved only on this device and are separate from app-observed learning.")
                    .font(.caption).foregroundStyle(MatherTheme.cardSubtitle)
                if let issue = observationStore.storageIssue {
                    Text(issue.message).font(.subheadline).foregroundStyle(MatherTheme.coral)
                        .accessibilityIdentifier("parent-observation-storage-error")
                }
                ForEach(observations.prefix(3)) { observation in
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Parent report · \(observation.questID.conceptTitle)").font(.headline)
                        Text(observation.occurredAt.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                        Text(observation.outcome.title).font(.subheadline)
                    }.foregroundStyle(MatherTheme.ink).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(MatherTheme.softBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityElement(children: .combine).accessibilityIdentifier("parent-offscreen-observation")
                }
                ForEach(selectedLearningSessions.prefix(4), id: \.id) { session in
                    let attempts = ParentLearningEvidenceSummary.attempts(from: session.itemAttemptsData)
                    let summary = ParentLearningEvidenceSummary(attempts: attempts)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(session.activityTitle ?? session.threadId.replacingOccurrences(of: "-", with: " ").capitalized).font(.headline)
                        Text(session.startedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(MatherTheme.cardSubtitle)
                        Text(attempts.isEmpty ? "Earlier activity history; item-level evidence was not recorded." : "\(summary.independent)/\(summary.tasksAttempted) tasks correct without app hints · \(summary.independentTransfers)/\(summary.freshProbes) fresh probes")
                            .font(.subheadline).foregroundStyle(MatherTheme.cardSubtitle)
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(MatherTheme.panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }
    private func observationSheet(profileID: String) -> some View {
        NavigationStack {
            Form {
                Section("Concept and offscreen activity") {
                    Picker("Concept", selection: $observationQuest) {
                        ForEach(LearningQuestID.allCases) { quest in Text(quest.conceptTitle).tag(quest) }
                    }.accessibilityIdentifier("parent-observation-concept")
                    Text(observationQuest.offscreenPrompt)
                }
                Section("What did you notice?") {
                    Picker("Parent observation", selection: $observationOutcome) {
                        ForEach(ParentOffscreenOutcome.allCases) { outcome in Text(outcome.title).tag(outcome) }
                    }.pickerStyle(.inline).accessibilityIdentifier("parent-observation-outcome")
                    Text("This is your report, not a scored test. The date is saved with the selected child's concept. No recording is needed.")
                        .font(.caption)
                }
                Button("Save parent observation") {
                    guard profileID == appModel.profileStore.activeProfileId else { return }
                    if observationStore.record(profileID: profileID, questID: observationQuest, outcome: observationOutcome) != nil { observationPresentation = nil }
                    else { observationError = observationStore.storageIssue?.message ?? "This observation could not be saved. Please try again." }
                }.frame(minHeight: 80).accessibilityIdentifier("parent-observation-save")
                    .disabled(profileID != appModel.profileStore.activeProfileId)
                if let observationError {
                    Text(observationError).foregroundStyle(MatherTheme.coral).accessibilityIdentifier("parent-observation-save-error")
                }
            }
            .navigationTitle("Offscreen observation")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { observationPresentation = nil } } }
        }
    }
    private func evidenceTile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(value).font(.title.bold()).foregroundStyle(MatherTheme.accent); Text(label).font(.caption).foregroundStyle(MatherTheme.cardSubtitle) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var legacyDeviceActivityCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Earlier device activity").font(.headline)
                Text("Explorer activity saved before child profiles were separated remains on this device. Its ownership is unknown, so it does not count as this child's learning confidence.")
                    .font(.subheadline).foregroundStyle(MatherTheme.cardSubtitle)
            }
        }
    }

    private func explorerLabProgressCard(summary: ParentSummaryExplorerLabSummary) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Explorer Lab")
                            .font(.title3.weight(.bold))
                        Text(summary.subtitle)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(MatherTheme.cardSubtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "sparkles")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(MatherTheme.accent)
                        .accessibilityHidden(true)
                }

                if summary.rows.isEmpty {
                    Text("No Explorer Lab practice yet. Lane progress appears after a mode, card, or concept is practiced.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(MatherTheme.cardSubtitle)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MatherTheme.panel.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    ForEach(summary.rows) { row in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(row.laneTitle)
                                    .font(.headline.weight(.bold))
                                Spacer(minLength: 8)
                                Text(row.masteryLabel)
                                    .font(.subheadline.weight(.black))
                                    .foregroundStyle(MatherTheme.accent)
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                            }
                            Text(row.detailLabel)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(MatherTheme.cardSubtitle)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .background(MatherTheme.panel.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("parent-summary-explorer-lab")
        }
    }


    private func parentSummaryBottomAffordance(hasAnyHistory: Bool) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: hasAnyHistory ? "arrow.right.circle.fill" : "play.circle.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(MatherTheme.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hasAnyHistory ? "Ready for the next activity?" : "Start a session to fill this summary")
                            .font(.headline.weight(.bold))
                        Text(hasAnyHistory ? "Return home to keep playing, or adjust settings before the next session." : "After a game or Make & Break session, recent progress and scores appear here.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(MatherTheme.cardSubtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                if ResponsiveLayout.isWide(horizontalSizeClass) {
                    HStack(spacing: 12) {
                        bottomButtons
                    }
                } else {
                    VStack(spacing: 12) {
                        bottomButtons
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("parent-summary-bottom-affordance")
    }

    private var bottomButtons: some View {
        Group {
            Button("Home") {
                appModel.engine.showHome()
            }
            .buttonStyle(PrimaryActionButtonStyle())

            Button("Settings") {
                appModel.engine.showSettings()
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.softBlue.opacity(0.7)))
            .accessibilityIdentifier("parent-summary-bottom-settings")
        }
    }

    private var parentActionButtons: some View {
        LazyVGrid(
            columns: ResponsiveLayout.parentActionColumns(for: horizontalSizeClass),
            spacing: 16
        ) {
            Button("Continue an idea on another device") {
                let id = appModel.profileStore.activeProfileId
                companionPresentation = ParentCompanionPresentation(profileID: id,
                    name: appModel.profileStore.profiles.first(where: { $0.id == id })?.name ?? "Child")
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.softBlue.opacity(0.7)))
            .accessibilityIdentifier("parent-summary-companion")
            Button("Settings") {
                appModel.engine.showSettings()
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.softBlue.opacity(0.7)))

            Button("Home") {
                appModel.engine.showHome()
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.warm.opacity(0.7)))
        }
    }

    private func paceLabel(_ ms: Int) -> String {
        guard ms > 0 else { return "—" }
        let seconds = ms / 1000
        return seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(seconds % 60)s"
    }

    private func makeBreakScorecard(digest: ParentDigest) -> some View {
        LazyVGrid(
            columns: ResponsiveLayout.statColumns(for: horizontalSizeClass),
            spacing: 12
        ) {
            StatTile(
                value: "\(digest.problemsCompleted)",
                label: "Problems done",
                icon: "checkmark.circle.fill",
                color: MatherTheme.accent
            )
            StatTile(
                value: "\(Int(digest.firstAttemptAccuracy * 100))%",
                label: "First try",
                icon: "star.fill",
                color: MatherTheme.warm
            )
            StatTile(
                value: "\(digest.transferCorrectCount)",
                label: "Transfers",
                icon: "arrow.triangle.2.circlepath",
                color: MatherTheme.softBlue
            )
            StatTile(
                value: paceLabel(digest.medianLatencyMs),
                label: "Avg pace",
                icon: "clock.fill",
                color: Color.purple.opacity(0.7)
            )
        }
        .accessibilityIdentifier("parent-summary-scorecard")
    }

    private func makeBreakInsufficientProgressCard(hasGameScores: Bool) -> some View {
        CardSurface {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .foregroundStyle(MatherTheme.accent)
                    .font(.title3.weight(.bold))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("No completed Make & Break practice yet")
                        .font(.title3.weight(.bold))
                    Text(hasGameScores ? "Make & Break mastery scores appear after a completed Make & Break session. Recent game scores are shown below." : "Complete Make & Break to see mastery scores here.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(MatherTheme.cardSubtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("parent-summary-make-break-insufficient-progress")
        }
    }

    private func historyCaption(totalCount: Int, visibleCount: Int) -> String {
        guard totalCount > 0 else { return "No saved sessions yet." }
        if totalCount == visibleCount {
            return "\(totalCount) saved locally across all games"
        }
        return "Showing latest \(visibleCount) of \(totalCount) saved locally across all games"
    }

    private func recentGameScoresCard(scores: [ParentSummaryGameScore]) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 10) {
                Text("Game scores")
                    .font(.title3.weight(.bold))
                Text("Recent scores saved locally across non-Make & Break games.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MatherTheme.cardSubtitle)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(scores) { score in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(MatherTheme.warm)
                            .frame(width: 28, height: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(score.gameName)
                                .font(.headline.weight(.bold))
                            Text(score.scoreText)
                                .font(.title3.weight(.black))
                                .foregroundStyle(MatherTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            if let detail = score.detail {
                                Text(detail)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(MatherTheme.cardSubtitle)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text(score.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(MatherTheme.cardSubtitle)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(MatherTheme.panel.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityIdentifier("parent-summary-game-scores")
        }
    }

    private func profileOverviewCard(count: Int) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 10) {
                Text("Profile overview")
                    .font(.title3.weight(.bold))
                ForEach(profiles.filter { $0.id == appModel.profileStore.activeProfileId }, id: \.id) { profile in
                    HStack {
                        Text("\(profile.emoji) \(profile.name)")
                        Spacer()
                        Text(count == 1 ? "1 session" : "\(count) sessions")
                            .accessibilityIdentifier("parent-profile-session-count")
                            .foregroundStyle(MatherTheme.cardSubtitle)
                    }
                }
            }
        }
    }

    private func nextTargetCard(digest: ParentDigest) -> some View {
        CardSurface {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(MatherTheme.warm)
                    .font(.title3)
                Text(digest.nextTargetHint)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func recentSessionsCard(rows: [ParentSummaryHistoryRow], totalCount: Int) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 10) {
                Text("Recent sessions")
                    .font(.title3.weight(.bold))
                Text(historyCaption(totalCount: totalCount, visibleCount: rows.count))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MatherTheme.cardSubtitle)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(index == 0 ? "Latest" : "Recent \(index + 1)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(MatherTheme.accent)
                            Text(row.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MatherTheme.cardSubtitle)
                            if let profile = profiles.first(where: { $0.id == row.profileId }) {
                                Text("\(profile.emoji) \(profile.name)")
                                    .font(.caption)
                                    .foregroundStyle(MatherTheme.cardSubtitle)
                            }
                            Text(row.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline.weight(.semibold))
                            Text(row.detail)
                                .font(.caption)
                                .foregroundStyle(MatherTheme.cardSubtitle)
                        }
                        Spacer()
                        if row.source == .game {
                            Text("Game")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(MatherTheme.warm)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(MatherTheme.warm.opacity(0.14))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(10)
                    .background(index == 0 ? MatherTheme.warm.opacity(0.2) : Color.secondary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("parent-summary-session-\(index)")
                }
            }
        }
    }

    private func recentProgressCard(points: [ParentSummaryTrendPoint]) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recent progress")
                            .font(.title3.weight(.bold))
                        Text("Local, on-device history from recent Make & Break sessions.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(MatherTheme.cardSubtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(MatherTheme.accent)
                        .accessibilityHidden(true)
                }

                if points.count < 2 {
                    Text("Complete more sessions to see a trend.")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(MatherTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 96, alignment: .center)
                        .background(MatherTheme.panel.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    TrendSparkline(points: points)
                        .frame(height: 132)
                        .accessibilityIdentifier("parent-summary-recent-progress-chart")
                    HStack(alignment: .top, spacing: 12) {
                        trendSummary(label: "First try", value: points.last?.accuracyLabel ?? "—")
                        trendSummary(label: "Latest pace", value: points.last?.paceLabel ?? "—")
                        trendSummary(label: "Problems", value: points.last.map { "\($0.problemsCompleted)" } ?? "—")
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("parent-summary-recent-progress")
        }
    }

    private func trendSummary(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(MatherTheme.cardSubtitle)
                .tracking(1.1)
            Text(value)
                .font(.headline.weight(.black))
                .foregroundStyle(MatherTheme.ink)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(MatherTheme.panel.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

}


struct ParentSummaryOverview {
    var hasAnyHistory: Bool
    var validMakeBreakSummaries: [StoredSessionSummary]
    var gameScores: [ParentSummaryGameScore]

    var hasValidMakeBreakProgress: Bool {
        !validMakeBreakSummaries.isEmpty
    }

    var hasGameScores: Bool {
        !gameScores.isEmpty
    }

    var headerSubtitle: String {
        hasGameScores ? "Game scores" : "Make & Break"
    }

    static func make(
        summaries: [StoredSessionSummary],
        gameSessions: [StoredGameSession],
        gameScoreLimit: Int = 3
    ) -> ParentSummaryOverview {
        ParentSummaryOverview(
            hasAnyHistory: !summaries.isEmpty || !gameSessions.isEmpty,
            validMakeBreakSummaries: summaries.filter { $0.problemsCompleted > 0 },
            gameScores: ParentSummaryGameScore.recentScores(from: gameSessions, limit: gameScoreLimit)
        )
    }
}

struct ParentSummaryGameScore: Identifiable, Equatable {
    var id: String
    var profileId: String
    var gameName: String
    var startedAt: Date
    var scoreText: String
    var detail: String?

    static func recentScores(
        from gameSessions: [StoredGameSession],
        limit: Int
    ) -> [ParentSummaryGameScore] {
        gameSessions
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(limit)
            .map {
                ParentSummaryGameScore(
                    id: $0.id,
                    profileId: $0.profileId,
                    gameName: $0.gameName,
                    startedAt: $0.startedAt,
                    scoreText: "\($0.scoreValue) \($0.scoreLabel)",
                    detail: $0.detail
                )
            }
    }
}

struct ParentSummaryHistoryRow: Identifiable, Equatable {
    enum Source: Equatable {
        case makeAndBreak
        case game
        case learning
    }

    var id: String
    var source: Source
    var profileId: String
    var title: String
    var startedAt: Date
    var detail: String

    /// A score and its item-level evidence describe one session. Older game
    /// scores use a separate ID but preserve the engine's exact start time.
    static func timeline(
        profileID: String, summaries: [StoredSessionSummary],
        gameSessions: [StoredGameSession], learningSessions: [StoredGameplayThreadSession]
    ) -> [ParentSummaryHistoryRow] {
        let summaries = summaries.filter { $0.profileId == profileID }
        let games = gameSessions.filter { $0.profileId == profileID }
        let scores = recentRows(summaries: summaries, gameSessions: games, limit: .max)
        let summaryIDs = Set(summaries.map { profileID + "::" + $0.sessionId })
        let starts = Dictionary(grouping: games, by: \.gameName).mapValues { Set($0.map(\.startedAt)) }
        let activities = learningSessions.compactMap { session -> ParentSummaryHistoryRow? in
            guard session.profileId == profileID else { return nil }
            if session.threadId == "make-break", summaryIDs.contains(session.id) { return nil }
            if let name = ["sumSprint": "Sum Sprint", "roomQuest": "Room Quest"][session.threadId],
               starts[name]?.contains(session.startedAt) == true { return nil }
            let evidence = ParentLearningEvidenceSummary(attempts: ParentLearningEvidenceSummary.attempts(from: session.itemAttemptsData))
            let detail = evidence.tasksAttempted == 0 ? "Exploration" : "\(evidence.independent)/\(evidence.tasksAttempted) correct without app hints"
            return Self(id: "learning-" + session.id, source: .learning, profileId: profileID,
                        title: session.activityTitle ?? session.threadId, startedAt: session.startedAt, detail: detail)
        }
        return (scores + activities).sorted {
            $0.startedAt == $1.startedAt ? $0.id < $1.id : $0.startedAt > $1.startedAt
        }
    }

    static func recentRows(
        summaries: [StoredSessionSummary],
        gameSessions: [StoredGameSession],
        limit: Int
    ) -> [ParentSummaryHistoryRow] {
        let makeAndBreakRows = summaries.map { summary in
            ParentSummaryHistoryRow(
                id: "make-break-\(summary.sessionId)",
                source: .makeAndBreak,
                profileId: summary.profileId,
                title: summary.objectiveTitle,
                startedAt: summary.startedAt,
                detail: "\(summary.problemsCompleted) problems · \(Int(summary.firstAttemptAccuracy * 100))% first try"
            )
        }

        let gameRows = gameSessions.map { session in
            ParentSummaryHistoryRow(
                id: "game-\(session.id)",
                source: .game,
                profileId: session.profileId,
                title: session.gameName,
                startedAt: session.startedAt,
                detail: "\(session.scoreValue) \(session.scoreLabel)"
            )
        }

        return (makeAndBreakRows + gameRows)
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(limit)
            .map { $0 }
    }
}

struct ParentSummaryTrendPoint: Identifiable, Equatable {
    var id: String
    var startedAt: Date
    var accuracy: Double
    var problemsCompleted: Int
    var medianLatencyMs: Int
    var profileId: String

    var accuracyLabel: String {
        "\(Int((accuracy * 100).rounded()))%"
    }

    var paceLabel: String {
        guard medianLatencyMs > 0 else { return "—" }
        let seconds = medianLatencyMs / 1000
        return seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(seconds % 60)s"
    }

    static func recentPoints(
        from summaries: [StoredSessionSummary],
        limit: Int = 6,
        profileId: String? = nil
    ) -> [ParentSummaryTrendPoint] {
        summaries
            .filter { profileId == nil || $0.profileId == profileId }
            .sorted { $0.startedAt < $1.startedAt }
            .suffix(limit)
            .map {
                ParentSummaryTrendPoint(
                    id: $0.sessionId,
                    startedAt: $0.startedAt,
                    accuracy: min(max($0.firstAttemptAccuracy, 0), 1),
                    problemsCompleted: max($0.problemsCompleted, 0),
                    medianLatencyMs: max($0.medianLatencyMs, 0),
                    profileId: $0.profileId
                )
            }
    }
}

struct ParentSummaryExplorerLabSummary: Equatable {
    var rows: [ParentSummaryExplorerLabLaneRow]
    var activeLaneCount: Int
    var completedModeCount: Int

    var subtitle: String {
        guard activeLaneCount > 0 else {
            return "Lane, mode, concept, and mastery signals from Explorer Lab."
        }
        let laneNoun = activeLaneCount == 1 ? "lane" : "lanes"
        return "\(activeLaneCount) active \(laneNoun) · \(completedModeCount) modes completed"
    }

    static func make(
        profile: ExplorerLabMasteryProfile,
        limit: Int = 3
    ) -> ParentSummaryExplorerLabSummary {
        let orderedRows = CapabilityLaneRegistry.all.compactMap { descriptor -> ParentSummaryExplorerLabLaneRow? in
            guard let state = profile[descriptor.id],
                  ParentSummaryExplorerLabLaneRow.hasParentVisibleProgress(state)
            else {
                return nil
            }
            return ParentSummaryExplorerLabLaneRow(descriptor: descriptor, state: state)
        }
        .sorted { lhs, rhs in
            if lhs.masteryFraction == rhs.masteryFraction {
                return lhs.registryOrder < rhs.registryOrder
            }
            return lhs.masteryFraction > rhs.masteryFraction
        }

        return ParentSummaryExplorerLabSummary(
            rows: Array(orderedRows.prefix(limit)),
            activeLaneCount: orderedRows.count,
            completedModeCount: orderedRows.reduce(0) { $0 + $1.completedModeCount }
        )
    }
}

struct ParentSummaryExplorerLabLaneRow: Identifiable, Equatable {
    var id: CapabilityLaneID
    var registryOrder: Int
    var laneTitle: String
    var completedModeCount: Int
    var availableModeCount: Int
    var masteryFraction: Double
    var masteryLabel: String
    var nextModeLabel: String
    var conceptLabel: String

    var detailLabel: String {
        "\(completedModeCount) / \(availableModeCount) modes · \(nextModeLabel) · \(conceptLabel)"
    }

    init(descriptor: CapabilityLaneDescriptor, state: LaneMasteryState) {
        let registryOrder = CapabilityLaneRegistry.all.firstIndex { $0.id == descriptor.id } ?? 0
        let completedModeCount = state.completedModeCount
        self.id = descriptor.id
        self.registryOrder = registryOrder
        self.laneTitle = descriptor.title
        self.completedModeCount = completedModeCount
        self.availableModeCount = state.availableModes.count
        self.masteryFraction = state.masteryFraction
        self.masteryLabel = "\(Int((state.masteryFraction * 100).rounded()))% explored"
        self.nextModeLabel = state.nextRecommendedMode.map { "Try \($0.rawValue) next" } ?? "Choose any mode"
        self.conceptLabel = Self.conceptLabel(for: state)
    }

    static func hasParentVisibleProgress(_ state: LaneMasteryState) -> Bool {
        state.completedModeCount > 0
            || !state.reviewedCardIDs.isEmpty
            || state.conceptConfidence.values.contains { $0 > .introduced }
    }

    private static func conceptLabel(for state: LaneMasteryState) -> String {
        let steadyOrMastered = state.conceptConfidence.values.filter { $0 >= .steady }.count
        if steadyOrMastered > 0 {
            return "\(steadyOrMastered) steady concepts"
        }
        if state.conceptConfidence.values.contains(where: { $0 == .practicing }) {
            return "Concepts practicing"
        }
        if !state.reviewedCardIDs.isEmpty {
            return "\(state.reviewedCardIDs.count) cards reviewed"
        }
        return "Concepts introduced"
    }
}

private struct TrendSparkline: View {
    let points: [ParentSummaryTrendPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { proxy in
                let size = proxy.size
                let coordinates = chartCoordinates(in: size)

                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(MatherTheme.panel.opacity(0.55))

                    Path { path in
                        guard let first = coordinates.first else { return }
                        path.move(to: first)
                        coordinates.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(MatherTheme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))

                    ForEach(Array(coordinates.enumerated()), id: \.offset) { index, coordinate in
                        Circle()
                            .fill(index == coordinates.count - 1 ? MatherTheme.warm : MatherTheme.accent)
                            .overlay(Circle().stroke(MatherTheme.card, lineWidth: 3))
                            .frame(width: 15, height: 15)
                            .position(coordinate)
                    }
                }
            }
            .frame(minHeight: 84)

            HStack {
                Text("Oldest")
                Spacer()
                Text("Latest")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(MatherTheme.cardSubtitle)
        }
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let labels = points.map { "\($0.startedAt.formatted(date: .abbreviated, time: .omitted)): \($0.accuracyLabel) first try, \($0.problemsCompleted) problems, \($0.paceLabel) pace" }
        return "Recent progress trend. " + labels.joined(separator: "; ")
    }

    private func chartCoordinates(in size: CGSize) -> [CGPoint] {
        let inset: CGFloat = 16
        let width = max(size.width - inset * 2, 1)
        let height = max(size.height - inset * 2, 1)
        let maxProblems = max(points.map(\.problemsCompleted).max() ?? 1, 1)

        return points.enumerated().map { index, point in
            let xProgress = points.count <= 1 ? 0.5 : CGFloat(index) / CGFloat(points.count - 1)
            let accuracyWeight = CGFloat(point.accuracy) * 0.72
            let progressWeight = (CGFloat(point.problemsCompleted) / CGFloat(maxProblems)) * 0.28
            let yProgress = min(max(accuracyWeight + progressWeight, 0), 1)
            return CGPoint(x: inset + width * xProgress, y: inset + height * (1 - yProgress))
        }
    }
}

private struct StatTile: View {
    let value: String
    let label: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: icon)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            Text(value)
                .font(.system(.title, design: .rounded).weight(.black))
                .foregroundStyle(MatherTheme.ink)
                .minimumScaleFactor(0.72)
                .lineLimit(1)
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MatherTheme.cardSubtitle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 118, alignment: .topLeading)
        .padding(16)
        .background(MatherTheme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(color.opacity(0.36), lineWidth: 1.5)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(color.opacity(0.9))
                .frame(width: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("parent-summary-stat-\(label.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }
}


struct ParentLearningEvidenceSummary: Equatable {
    let exposures: Int
    let independent: Int
    let supported: Int
    let independentTransfers: Int
    let tasksAttempted: Int
    let freshProbes: Int
    let unverifiedTransfers: Int
    init(attempts: [ItemAttempt]) {
        let unique = Array(Dictionary(attempts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values)
        struct TaskKey: Hashable {
            let activity: String
            let session: String
            let item: String
            let property: String?
            init(_ event: ItemAttempt) {
                activity = event.activityID; session = event.sessionID ?? event.id.uuidString
                item = event.entityID; property = event.propertyID
            }
        }
        let tasks = Dictionary(grouping: unique, by: TaskKey.init).values
        func success(_ task: [ItemAttempt]) -> Bool { task.contains { $0.outcome == .independentCorrect || $0.outcome == .supportedCorrect } }
        func hasSupport(_ task: [ItemAttempt]) -> Bool { task.contains { $0.appHintUsed == true || $0.outcome == .help || $0.outcome == .incorrect || $0.outcome == .supportedCorrect } }
        func transfer(_ task: [ItemAttempt]) -> Bool { task.contains { $0.propertyID == "transfer" || $0.stageID == "transfer" } }
        func attempted(_ task: [ItemAttempt]) -> Bool { task.contains { $0.outcome != .exposure } }
        exposures = unique.filter { $0.outcome == .exposure }.count
        tasksAttempted = tasks.filter(attempted).count
        independent = tasks.filter { success($0) && !hasSupport($0) }.count
        supported = tasks.filter { success($0) && hasSupport($0) }.count
        freshProbes = tasks.filter { transfer($0) && attempted($0) && $0.contains { $0.isFreshProbe == true } }.count
        independentTransfers = tasks.filter { transfer($0) && success($0) && !hasSupport($0) && $0.contains { $0.isFreshProbe == true } }.count
        unverifiedTransfers = tasks.filter { transfer($0) && attempted($0) && $0.allSatisfy { $0.isFreshProbe == nil } }.count
    }
    static func attempts(from data: Data?) -> [ItemAttempt] {
        data.flatMap { try? JSONDecoder().decode([ItemAttempt].self, from: $0) } ?? []
    }
    static func make(records: [StoredGameplayProgressRecord]) -> Self {
        Self(attempts: records.flatMap { attempts(from: $0.itemAttemptsData) })
    }
}

struct ParentLearningConceptEvidence: Identifiable, Equatable {
    let id: String
    let title: String
    let questID: LearningQuestID?
    let latestDate: Date
    let summary: ParentLearningEvidenceSummary
    static func rows(from attempts: [ItemAttempt]) -> [Self] {
        Dictionary(grouping: attempts, by: { LearningQuestID.matching(conceptID: $0.conceptID)?.conceptID ?? $0.conceptID }).map { concept, events in
            let quest = LearningQuestID.matching(conceptID: concept)
            return Self(id: concept, title: quest?.conceptTitle ?? concept.replacingOccurrences(of: "-", with: " ").capitalized,
                questID: quest, latestDate: events.map(\.occurredAt).max() ?? .distantPast,
                summary: ParentLearningEvidenceSummary(attempts: events))
        }.sorted { $0.latestDate == $1.latestDate ? $0.id < $1.id : $0.latestDate > $1.latestDate }
    }
}
