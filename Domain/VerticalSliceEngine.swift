import Foundation
import Observation

enum AppRoute: Hashable {
    case home
    case sessionConfig
    case session
    case sessionSummary
    case parentSummary
    case settings
    case roomQuest
    case sumSprint
    case symmetryFold
    case rectangleFactory
    case factoryCards
    case angleCannon
    case twoFingerProtractor
    case gravityArtist
    case compassAngles
    case lab
    case labGames
    case labLane(CapabilityLaneID)
    case memory
    case memoryDeck(MemoryDeckKind)
    case labRememberStage(LabRememberStageDeckID)
    case waterCycle
    case gameplayThread(GameplayThreadID)
    case soundVolume
    case shapeGeometry
    case learningQuest(LearningQuestID)
}

@MainActor
@Observable
final class VerticalSliceEngine {
    private(set) var route: AppRoute = .home
    private(set) var gameplayReturnRoute: AppRoute?
    private(set) var config = SliceConfig()
    private(set) var problems: [SliceProblem] = []
    private(set) var currentProblemIndex = 0
    private(set) var currentSession = SliceSession(sessionId: UUID(), startedAt: .now, endedAt: nil, problems: [], schemaVersion: TelemetryWriter.schemaVersion)
    private(set) var currentStage: SliceStage = .concrete
    private(set) var currentProblemState = ProblemState()
    private var sessionStartedAt: Date = .now
    private var problemStartedAt: Date = .now
    private var problemResponseCount = 0
    private var problemErrorCount = 0
    private var problemTransferCompleted = false
    private let sessionTimeLimitSeconds: TimeInterval = 7 * 60
    private let gravitySplitTiltStep: Double = 0.16

    var concreteWarmCount = 0
    var concreteAccentCount = 0
    var splitLeftCount = 0
    var equationLeftInput = ""
    var equationRightInput = ""
    var transferLeftCount = 0
    var transferRightCount = 0
    private(set) var bondMatchState: BondMatchState? = nil
    private(set) var gravitySplitState: GravitySplitState? = nil
    private(set) var sumSprintBurstState: SumSprintBurstState? = nil
    /// Recorded on the first tilt sample after the stage becomes active.
    /// All subsequent tilt is computed as a delta from this neutral position,
    /// so the puzzle cannot be accidentally solved by simply picking up the device.
    private var gravitySplitNeutralRoll: Double? = nil
    var feedbackMessage = "Tap Play to start."
    var showCelebration = false
    var completedSummary: SessionSummaryDraft?

    private var pendingStageAdvanceTask: Task<Void, Never>?
    private var pendingStageAdvanceToken: UUID?

    private let telemetryWriter: TelemetryWriter
    private let featureFlags: FeatureFlagService
    private let speechService: SpeechService
    private let hapticsService: HapticsService
    private let saveSummary: (SessionSummaryDraft) -> Void
    var onSessionComplete: ((SessionSummaryDraft) -> Void)?
    var activityProfileIDProvider: () -> String = { KidProfilePersistence.defaultProfileId }
    private(set) var activityProfileID = KidProfilePersistence.defaultProfileId
    var onItemAttempt: ((ItemAttempt, String) -> Void)?
    var onActivityResult: ((ActivityResult) -> Void)?
    private var itemAttempts: [ItemAttempt] = []
    private var completedStageIDs: Set<String> = []
    private var initialStageOverride: SliceStage?
    // Injected so unit tests can pass 0 to skip the animation delay.
    let celebrationDuration: TimeInterval
    // Frozen at startSession(); never changes mid-session.
    // Unit tests can inject any SliceTheme to verify prompt routing.
    private(set) var activeTheme: any SliceTheme
    // When a custom theme is injected at init time, startSession() preserves it
    // instead of resolving from featureFlags. This lets unit tests use arbitrary
    // theme implementations (e.g. RocketTheme) without registering them in flags.
    private let hasInjectedTheme: Bool
    // Per-problem theme rotation for VehicleTheme — one spec per problem, cycling
    // through VehicleSpec.pool. Empty for ClassicTheme or injected-theme sessions.
    private var problemThemes: [any SliceTheme] = []
    weak var progressStore: GameplayProgressStore?
    private var isStandaloneFinale = false
    private var sessionThemeID: String?

    // Use the same per-learner envelope and reset path as the card games.
    private struct SavedSession: Codable {
        let config: SliceConfig
        let session: SliceSession
        let problems: [SliceProblem]
        let index: Int
        let state: ProblemState
        let elapsed, problemElapsed: TimeInterval
        let responses, errors: Int
        let transferCompleted: Bool
        let warm, accent, split, transferLeft, transferRight: Int
        let equationLeft, equationRight, feedback: String
        let gravity: GravitySplitState?
        let bonds: BondMatchState?
        let sums: SumSprintBurstState?
        let attempts: [ItemAttempt]
        let stages: Set<String>
        let theme: String
        let vehicles: [String]
    }


    init(
        featureFlags: FeatureFlagService,
        telemetryWriter: TelemetryWriter,
        speechService: SpeechService,
        hapticsService: HapticsService = HapticsService(),
        activeTheme: (any SliceTheme)? = nil,
        celebrationDuration: TimeInterval = 1.5,
        saveSummary: @escaping (SessionSummaryDraft) -> Void
    ) {
        self.featureFlags = featureFlags
        self.telemetryWriter = telemetryWriter
        self.speechService = speechService
        self.hapticsService = hapticsService
        self.hasInjectedTheme = activeTheme != nil
        self.activeTheme = activeTheme ?? ClassicTheme()
        self.celebrationDuration = celebrationDuration
        self.saveSummary = saveSummary
    }

    var currentProblem: SliceProblem? {
        guard problems.indices.contains(currentProblemIndex) else { return nil }
        return problems[currentProblemIndex]
    }

    var currentNumberStoryPrompt: NumberStoryPrompt? {
        guard let currentProblem else { return nil }
        return NumberStoryGenerator.prompt(for: currentProblem, themeId: sessionThemeID ?? featureFlags.selectedThemeId)
    }

    var currentStoryPrompt: NumberStoryPrompt? {
        currentNumberStoryPrompt
    }

    var progressLabel: String {
        guard !problems.isEmpty else { return "0 / 0" }
        return "\(min(currentProblemIndex + 1, problems.count)) / \(problems.count)"
    }

    var concreteCount: Int { concreteWarmCount + concreteAccentCount }
    var sumSprintStageCardCount: Int { sumSprintBurstState?.totalPairs ?? 0 }

    func show(_ route: AppRoute) {
        cancelPendingStageAdvance()
        gameplayReturnRoute = nil
        self.route = route
    }

    func showSettings() { show(.settings) }
    func showHome() { show(.home) }
    func showParentSummary() { show(.parentSummary) }
    func showSessionConfig() { show(.sessionConfig) }
    func showRoomQuest() { show(.roomQuest) }
    func showSumSprint() { show(.sumSprint) }
    func showSymmetryFold() { show(.symmetryFold) }
    func showRectangleFactory() { show(.rectangleFactory) }
    func showFactoryCards() { show(.factoryCards) }
    func showAngleCannon() { show(.angleCannon) }
    func showTwoFingerProtractor() { show(.twoFingerProtractor) }
    func showGravityArtist() { show(.gravityArtist) }
    func showCompassAngles() { show(.compassAngles) }
    func showLab() { show(.lab) }
    func showLabGames() { show(.labGames) }
    func showLearningQuest(_ questID: LearningQuestID) { show(.learningQuest(questID)) }
    func showLabLane(_ laneID: CapabilityLaneID) { show(.labLane(laneID)) }
    func showMemory() { show(.memory) }
    func showLabRememberStage(_ deckID: LabRememberStageDeckID) { show(.labRememberStage(deckID)) }
    func showCountriesGameplayThread() { showGameplayThread(.countries) }
    func showWaterCycle() { showGameplayThread(.waterCycle) }
    func showLegacyWaterCycleLab() { show(.waterCycle) }
    func showGameplayThread(_ id: GameplayThreadID, returnRoute: AppRoute? = nil) {
        showActivity(.gameplayThread(id), returnRoute: returnRoute)
    }

    /// A launch boundary freezes the origin until Back/Done. Explicit Home
    /// navigation still clears it through showHome().
    func showActivity(_ route: AppRoute, returnRoute: AppRoute? = nil) {
        cancelPendingStageAdvance()
        gameplayReturnRoute = returnRoute
        self.route = route
    }

    func returnFromGameplay(defaultRoute: AppRoute = .lab) {
        route = gameplayReturnRoute ?? defaultRoute
        gameplayReturnRoute = nil
    }
    func showSoundVolume() { show(.soundVolume) }
    func showShapeGeometry() { show(.shapeGeometry) }

    func startBondBlastFinale(target: Int = 10) {
        updateConfig(problemCount: 1, minTarget: target, maxTarget: target)
        initialStageOverride = .bondMatch
        startSession()
    }

    var resumeLabel: String? {
        guard let saved = savedSession else { return nil }
        return "Continue Make & Break · \(saved.index + 1) of \(saved.problems.count)"
    }

    private var savedSession: SavedSession? {
        let owner = activityProfileIDProvider()
        guard let checkpoint = progressStore?.checkpoint(for: "make-break"),
              checkpoint.profileID == owner, checkpoint.activityID == "make-break",
              let saved = try? JSONDecoder().decode(SavedSession.self, from: checkpoint.payload),
              saved.session.sessionId.uuidString == checkpoint.sessionID,
              saved.session.endedAt == nil, saved.problems.indices.contains(saved.index),
              saved.state.stage != .done, saved.session.problems.count == saved.index,
              saved.attempts.allSatisfy({ $0.profileID == owner }),
              saved.problems.allSatisfy({ (1...1_000).contains($0.target) && $0.decompositionA >= 0 &&
                  $0.decompositionA <= $0.target && $0.decompositionB == $0.target - $0.decompositionA })
        else { return nil }
        return saved
    }

    @discardableResult
    func saveSessionProgress() -> Bool {
        guard route == .session, let progressStore, !isStandaloneFinale, !showCelebration,
              activityProfileID == activityProfileIDProvider(), currentProblem != nil else { return false }
        let now = Date()
        let snapshot = SavedSession(
            config: config, session: currentSession, problems: problems, index: currentProblemIndex,
            state: currentProblemState, elapsed: now.timeIntervalSince(sessionStartedAt),
            problemElapsed: now.timeIntervalSince(problemStartedAt), responses: problemResponseCount,
            errors: problemErrorCount, transferCompleted: problemTransferCompleted,
            warm: concreteWarmCount, accent: concreteAccentCount, split: splitLeftCount,
            transferLeft: transferLeftCount, transferRight: transferRightCount,
            equationLeft: equationLeftInput, equationRight: equationRightInput, feedback: feedbackMessage,
            gravity: gravitySplitState, bonds: bondMatchState, sums: sumSprintBurstState,
            attempts: itemAttempts, stages: completedStageIDs, theme: sessionThemeID ?? featureFlags.selectedThemeId,
            vehicles: problemThemes.map(\.counterNoun)
        )
        guard let payload = try? JSONEncoder().encode(snapshot) else { return false }
        progressStore.saveCheckpoint(QuestCheckpoint(activityID: "make-break", sessionID: currentSession.sessionId.uuidString,
            startedAt: currentSession.startedAt, payload: payload, profileID: activityProfileID))
        return progressStore.checkpoint(for: "make-break")?.payload == payload && savedSession != nil
    }

    var sessionExitLabel: String { isStandaloneFinale ? "Go to Home" : "Save and go Home" }

    func leaveSession() -> Bool {
        guard isStandaloneFinale || saveSessionProgress() else { return false }
        speechService.stop()
        showHome()
        return true
    }

    @discardableResult
    func resumeSession() -> Bool {
        guard let saved = savedSession else { return false }
        cancelPendingStageAdvance()
        activityProfileID = activityProfileIDProvider()
        isStandaloneFinale = false
        sessionThemeID = saved.theme
        config = saved.config
        config.audioEnabled = featureFlags.audioEnabled
        problems = saved.problems
        currentSession = saved.session
        currentProblemIndex = saved.index
        currentProblemState = saved.state
        currentStage = saved.state.stage
        sessionStartedAt = Date().addingTimeInterval(-max(0, saved.elapsed))
        problemStartedAt = Date().addingTimeInterval(-max(0, saved.problemElapsed))
        problemResponseCount = saved.responses
        problemErrorCount = saved.errors
        problemTransferCompleted = saved.transferCompleted
        concreteWarmCount = saved.warm
        concreteAccentCount = saved.accent
        splitLeftCount = saved.split
        transferLeftCount = saved.transferLeft
        transferRightCount = saved.transferRight
        equationLeftInput = saved.equationLeft
        equationRightInput = saved.equationRight
        feedbackMessage = saved.feedback
        gravitySplitNeutralRoll = nil
        gravitySplitState = saved.gravity
        bondMatchState = saved.bonds
        sumSprintBurstState = saved.sums
        itemAttempts = saved.attempts
        completedStageIDs = saved.stages
        completedSummary = nil
        problemThemes = []
        if !hasInjectedTheme {
            switch saved.theme {
            case "vehicle":
                problemThemes = saved.vehicles.map { noun in
                    VehicleTheme(spec: VehicleSpec.pool.first { $0.counterNoun == noun } ?? .car)
                }
                activeTheme = problemThemes.indices.contains(saved.index) ? problemThemes[saved.index] : VehicleTheme()
            case "space", "planets": activeTheme = SpaceTheme()
            default: activeTheme = ClassicTheme()
            }
        }
        telemetryWriter.resumeSession(sessionId: currentSession.sessionId)
        route = .session
        replayPrompt()
        return true
    }

    func startSession() {
        activityProfileID = activityProfileIDProvider()
        isStandaloneFinale = initialStageOverride == .bondMatch
        sessionThemeID = featureFlags.selectedThemeId
        if !isStandaloneFinale { progressStore?.clearCheckpoint(for: "make-break") }
        cancelPendingStageAdvance()
        // Freeze the active theme from the user's current selection — unless a custom
        // theme was injected at init time (e.g. in unit tests using an arbitrary theme).
        if !hasInjectedTheme {
            switch featureFlags.selectedThemeId {
            case "vehicle":
                config.audioEnabled = featureFlags.audioEnabled
                config.deterministicMode = featureFlags.testModeEnabled
                problems = ProblemGenerator.generateProblems(config: config)
                let pool = featureFlags.testModeEnabled
                    ? VehicleSpec.pool
                    : Self.randomizedVehiclePool(from: VehicleSpec.pool)
                problemThemes = problems.indices.map { i in VehicleTheme(spec: pool[i % pool.count]) }
                activeTheme = problemThemes[0]
            case "space", "planets":
                activeTheme = SpaceTheme()
                problemThemes = []
                config.audioEnabled = featureFlags.audioEnabled
                config.deterministicMode = featureFlags.testModeEnabled
                problems = ProblemGenerator.generateProblems(config: config)
            default:
                activeTheme = ClassicTheme()
                problemThemes = []
                config.audioEnabled = featureFlags.audioEnabled
                config.deterministicMode = featureFlags.testModeEnabled
                problems = ProblemGenerator.generateProblems(config: config)
            }
        } else {
            problemThemes = []
            config.audioEnabled = featureFlags.audioEnabled
            config.deterministicMode = featureFlags.testModeEnabled
            problems = ProblemGenerator.generateProblems(config: config)
        }
        itemAttempts = []
        completedStageIDs = []
        currentProblemIndex = 0
        currentStage = initialStageForCurrentRoute()
        initialStageOverride = nil
        currentProblemState = ProblemState(stage: currentStage)
        problemResponseCount = 0
        problemErrorCount = 0
        problemTransferCompleted = false
        currentSession = SliceSession(
            sessionId: UUID(),
            startedAt: .now,
            endedAt: nil,
            problems: [],
            schemaVersion: TelemetryWriter.schemaVersion
        )
        concreteWarmCount = 0
        concreteAccentCount = 0
        splitLeftCount = 0
        equationLeftInput = ""
        equationRightInput = ""
        transferLeftCount = 0
        transferRightCount = 0
        bondMatchState = nil
        gravitySplitState = nil
        sumSprintBurstState = nil
        gravitySplitNeutralRoll = nil
        feedbackMessage = promptForCurrentStage()
        showCelebration = false
        completedSummary = nil
        sessionStartedAt = .now
        problemStartedAt = .now
        speechService.resetSession()
        if currentStage == .bondMatch {
            prepareForStage(currentStage)
        } else if currentStage == .storyAnchor, let currentStoryPrompt {
            speechService.speak(currentStoryPrompt.spokenIntro, enabled: featureFlags.audioEnabled)
        } else {
            speechService.speakSessionIntro(activeTheme.sessionIntroPhrase(), enabled: featureFlags.audioEnabled)
        }

        do {
            try telemetryWriter.beginSession(sessionId: currentSession.sessionId, featureFlags: featureFlags)
            logProblemPresented()
        } catch {
            feedbackMessage = "Telemetry setup failed, but play can continue."
        }
        route = .session
    }

    private static func randomizedVehiclePool(from pool: [VehicleSpec]) -> [VehicleSpec] {
        guard pool.count > 1 else { return pool }
        var shuffled = pool.shuffled()
        // Build 58 feedback showed the first vehicle always as cars. Keep non-test
        // sessions fresh by preventing the first problem from defaulting to car.
        if shuffled.first?.counterNoun == VehicleSpec.car.counterNoun {
            shuffled.append(shuffled.removeFirst())
        }
        return shuffled
    }

    func updateConfig(
        problemCount: Int? = nil,
        minTarget: Int? = nil,
        maxTarget: Int? = nil,
        audioEnabled: Bool? = nil
    ) {
        if let problemCount { config.maxProblems = problemCount }
        if let minTarget { config.minTarget = minTarget }
        if let maxTarget { config.maxTarget = maxTarget }
        if let audioEnabled { config.audioEnabled = audioEnabled }
    }

    func adjustConcrete(by delta: Int) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        setConcreteTotal(concreteCount + delta)
    }

    func adjustConcrete(by delta: Int, side: ConcreteGroup) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard let currentProblem else { return }
        guard currentProblem.target <= 20 else {
            setConcreteTotal(concreteCount + delta)
            return
        }
        switch side {
        case .warm:
            let maxWarm = min(10, max(currentProblem.target - concreteAccentCount, 0))
            concreteWarmCount = min(max(concreteWarmCount + delta, 0), maxWarm)
            recordInteraction(action: "place_warm", value: concreteWarmCount)
        case .accent:
            let maxAccent = min(10, max(currentProblem.target - concreteWarmCount, 0))
            concreteAccentCount = min(max(concreteAccentCount + delta, 0), maxAccent)
            recordInteraction(action: "place_accent", value: concreteAccentCount)
        }
        #if targetEnvironment(simulator)
        print("[Mather][concrete] warm=\(concreteWarmCount) accent=\(concreteAccentCount) total=\(concreteCount) target=\(currentProblem.target)")
        #endif
    }

    func moveSplit(delta: Int) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard let currentProblem else { return }
        splitLeftCount = min(max(splitLeftCount + delta, 0), currentProblem.target)
        recordInteraction(action: "split", value: splitLeftCount)
        #if targetEnvironment(simulator)
        print("[Mather][split] left=\(splitLeftCount) right=\(currentProblem.target - splitLeftCount)")
        #endif
    }

    func appendEquationDigit(_ digit: Int, side: EquationSide) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        switch side {
        case .left:
            equationLeftInput = appendDigit(to: equationLeftInput, digit: digit)
        case .right:
            equationRightInput = appendDigit(to: equationRightInput, digit: digit)
        }
        recordInteraction(action: "select", value: digit)
    }

    func clearEquation(side: EquationSide) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        switch side {
        case .left: equationLeftInput = ""
        case .right: equationRightInput = ""
        }
    }

    var transferCount: Int { transferLeftCount + transferRightCount }

    func adjustTransfer(by delta: Int, side: TransferSide) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard let currentProblem else { return }
        let previousLeft = transferLeftCount
        let previousRight = transferRightCount
        switch side {
        case .left:
            transferLeftCount = min(max(transferLeftCount + delta, 0), currentProblem.target)
            recordInteraction(action: "transfer_left_place", value: transferLeftCount)
        case .right:
            transferRightCount = min(max(transferRightCount + delta, 0), currentProblem.target)
            recordInteraction(action: "transfer_right_place", value: transferRightCount)
        }

        if transferLeftCount != previousLeft || transferRightCount != previousRight {
            hapticsService.counterSettle(enabled: featureFlags.hapticsEnabled)
        }
    }

    func submitCurrentStage() {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard let currentProblem else { return }
        // Guard: ignore taps while celebration is playing — stage hasn't advanced yet
        // and a second submit would register as an erroneous attempt.
        guard !showCelebration else { return }
        currentProblemState.attempts += 1
        problemResponseCount += 1

        let isCorrect: Bool
        switch currentStage {
        case .storyAnchor:
            isCorrect = true
        case .concrete:
            isCorrect = concreteCount == currentProblem.target
        case .pictorial:
            isCorrect = splitLeftCount + (currentProblem.target - splitLeftCount) == currentProblem.target
        case .abstract:
            isCorrect = validateEquation(for: currentProblem)
        case .transfer:
            isCorrect = transferLeftCount == currentProblem.decompositionA
                && transferRightCount == currentProblem.decompositionB
        case .gravitySplit:
            isCorrect = gravitySplitState?.isLocked == true
        case .sumSprint:
            isCorrect = sumSprintBurstState?.isComplete == true
        case .bondMatch:
            // Bond Blast is not submitted via submitCurrentStage — pairs are matched
            // individually via matchPair(id:). This case is unreachable in practice.
            isCorrect = bondMatchState?.isComplete == true
        case .done:
            isCorrect = true
        }

        currentProblemState.isCorrect = isCorrect
        let response: String
        switch currentStage {
        case .abstract: response = equationLeftInput + " + " + equationRightInput
        case .transfer: response = "\(transferLeftCount) + \(transferRightCount)"
        default: response = "\(concreteCount) counters"
        }
        recordItemAttempt(correct: isCorrect, response: response)
        if isCorrect {
            if currentStage == .abstract, let left = Int(equationLeftInput), let right = Int(equationRightInput) {
                problems[currentProblemIndex] = SliceProblem(id: currentProblem.id, target: currentProblem.target, decompositionA: left, decompositionB: right, skillTag: currentProblem.skillTag, difficultyTier: currentProblem.difficultyTier)
            }
            completeStage(successMessage: successMessage(for: currentStage, problem: currentProblem))
        } else {
            problemErrorCount += 1
            feedbackMessage = feedbackMessageForFailure(stage: currentStage, problem: currentProblem)
            speechService.speak(feedbackMessage, enabled: featureFlags.audioEnabled)
            hapticsService.failure(enabled: featureFlags.hapticsEnabled)
        }
    }

    var visualPrompt: String { promptForCurrentStage() }

    func replayPrompt() {
        speechService.speak(promptForCurrentStage(), enabled: featureFlags.audioEnabled)
    }

    func playPromptFromSpeakerButton() {
        replayPrompt()
    }

    func startBuildingFromStoryAnchor() {
        guard currentStage == .storyAnchor else { return }
        let next = resolvedNextStage(after: currentStage)
        recordStageTransition(from: currentStage, to: next)
        currentStage = next
        currentProblemState.stage = next
        prepareForStage(next)
    }

    func selectSumSprintCard(id: UUID) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard currentStage == .sumSprint, var state = sumSprintBurstState,
              let tappedIndex = state.cards.firstIndex(where: { $0.id == id }),
              !state.cards[tappedIndex].isMatched else { return }

        recordInteraction(action: "sum_sprint_select", value: tappedIndex)

        if let selectedID = state.selectedCardID,
           let selectedIndex = state.cards.firstIndex(where: { $0.id == selectedID }) {
            guard selectedIndex != tappedIndex else {
                state.cards[tappedIndex].isSelected = false
                state.selectedCardID = nil
                sumSprintBurstState = state
                return
            }

            let selectedCard = state.cards[selectedIndex]
            let tappedCard = state.cards[tappedIndex]
            let isMatch = SumSprintBurstState.cardsFormValidMatch(selectedCard, tappedCard)
            problemResponseCount += 1
            if !isMatch { problemErrorCount += 1 }
            recordItemAttempt(correct: isMatch, response: selectedCard.content.displayText + " ↔ " + tappedCard.content.displayText, propertyID: selectedCard.content.displayText)

            state.cards[selectedIndex].isSelected = false
            state.cards[tappedIndex].isSelected = false
            state.selectedCardID = nil

            if isMatch {
                state.cards[selectedIndex].isMatched = true
                state.cards[tappedIndex].isMatched = true
                sumSprintBurstState = state
                try? telemetryWriter.append(
                    SliceEvent(type: .sumSprintCardAnswered, payload: [
                        "problem_id": currentProblem?.id.uuidString ?? "",
                        "pair_id": selectedCard.pairId.uuidString,
                        "correct": "true"
                    ])
                )
                if state.isComplete, let problem = currentProblem {
                    completeStage(successMessage: successMessage(for: .sumSprint, problem: problem))
                } else {
                    feedbackMessage = promptForCurrentStage()
                }
            } else {
                sumSprintBurstState = state
                try? telemetryWriter.append(
                    SliceEvent(type: .sumSprintCardAnswered, payload: [
                        "problem_id": currentProblem?.id.uuidString ?? "",
                        "pair_id": selectedCard.pairId.uuidString,
                        "correct": "false"
                    ])
                )
                feedbackMessage = "Try again. Match the sum sentence with its total before Bond Blast."
                speechService.speak(feedbackMessage, enabled: featureFlags.audioEnabled)
                hapticsService.failure(enabled: featureFlags.hapticsEnabled)
            }
        } else {
            for index in state.cards.indices {
                state.cards[index].isSelected = index == tappedIndex
            }
            state.selectedCardID = id
            sumSprintBurstState = state
        }
    }

    // MARK: - Bond Blast actions

    /// Called by BondMatchView when the child begins dragging or taps a left card.
    func bondDragStarted(pairId: UUID) {
        guard isBondBlastStage, !showCelebration else { return }
        hapticsService.cardPickup(enabled: featureFlags.hapticsEnabled)
        logBondMatchTelemetry("pair_drag_started", extra: ["pair_id": pairId.uuidString])
    }

    /// Called by BondMatchView when a dragged card is hovering near a snap target.
    func bondNearTarget() {
        guard isBondBlastStage, !showCelebration else { return }
        hapticsService.cardNearSnap(enabled: featureFlags.hapticsEnabled)
    }

    /// Called when the child successfully matches a complement pair.
    /// Advances to `.done` when all pairs are matched.
    func matchPair(id: UUID) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard isBondBlastStage,
              !showCelebration,
              pendingStageAdvanceTask == nil,
              let problem = currentProblem,
              var state = bondMatchState,
              let idx = state.pairs.firstIndex(where: { $0.id == id }),
              !state.pairs[idx].isMatched else { return }

        problemResponseCount += 1
        state.pairs[idx].isMatched = true
        let pair = state.pairs[idx]
        recordItemAttempt(correct: true, response: "\(pair.left) + \(pair.right)", propertyID: "bond-\(pair.left)-\(pair.right)")
        bondMatchState = state

        logBondMatchTelemetry("pair_matched", extra: [
            "left": String(pair.left),
            "right": String(pair.right),
            "match_count": String(state.matchCount)
        ])
        hapticsService.cardSnapCorrect(enabled: featureFlags.hapticsEnabled)

        if state.isComplete {
            let msg = "Amazing! You matched all the bonds for \(problem.target)!"
            completeStage(successMessage: msg)
        }
    }

    /// Called when the child drops a card on the wrong target.
    func mismatchPair() {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard isBondBlastStage, !showCelebration, let problem = currentProblem else { return }
        problemResponseCount += 1
        problemErrorCount += 1
        recordItemAttempt(correct: false, response: "mismatched bond")
        logBondMatchTelemetry("pair_mismatch", extra: [:])
        hapticsService.cardSnapMismatch(enabled: featureFlags.hapticsEnabled)
        let msg = "Try again! Find two numbers that make \(problem.target)."
        feedbackMessage = msg
        speechService.speak(msg, enabled: featureFlags.audioEnabled)
    }

    // MARK: - Gravity Split actions

    func adjustGravitySplitByTilt(_ tiltRoll: Double) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard currentStage == .gravitySplit,
              var state = gravitySplitState,
              !state.isLocked else { return }

        guard let neutralRoll = gravitySplitNeutralRoll else {
            gravitySplitNeutralRoll = tiltRoll
            return
        }

        let rollDelta = tiltRoll - neutralRoll
        let steps = Int((abs(rollDelta) / gravitySplitTiltStep).rounded(.down))
        guard steps > 0 else { return }

        let previousLeft = state.leftCount
        let previousRight = state.rightCount
        if rollDelta < 0 {
            state.adjustLeft(by: steps - state.leftCount)
        } else {
            state.adjustRight(by: steps - state.rightCount)
        }
        gravitySplitState = state

        if state.leftCount != previousLeft || state.rightCount != previousRight {
            hapticsService.counterSettle(enabled: featureFlags.hapticsEnabled)
            hapticsService.counterSlide(enabled: featureFlags.hapticsEnabled)
        }

        if state.isLocked, let problem = currentProblem {
            problemResponseCount += 1
            recordItemAttempt(correct: true, response: "\(state.leftCount) + \(state.rightCount)", outcomeOverride: .supportedCorrect)
            hapticsService.balanceLock(enabled: featureFlags.hapticsEnabled)
            completeStage(successMessage: successMessage(for: .gravitySplit, problem: problem))
        }
    }

    func adjustGravitySplitByTap(delta: Int, side: TransferSide = .left) {
        guard activityProfileIDProvider() == activityProfileID else { return }
        guard currentStage == .gravitySplit, var state = gravitySplitState,
              !state.isLocked else { return }

        let previousLeft = state.leftCount
        let previousRight = state.rightCount
        switch side {
        case .left:
            state.adjustLeft(by: delta)
        case .right:
            state.adjustRight(by: delta)
        }
        gravitySplitState = state

        if state.leftCount != previousLeft || state.rightCount != previousRight {
            hapticsService.counterSettle(enabled: featureFlags.hapticsEnabled)
            hapticsService.counterSlide(enabled: featureFlags.hapticsEnabled)
        }

        if state.isLocked, let problem = currentProblem {
            problemResponseCount += 1
            recordItemAttempt(correct: true, response: "\(state.leftCount) + \(state.rightCount)", outcomeOverride: .supportedCorrect)
            hapticsService.balanceLock(enabled: featureFlags.hapticsEnabled)
            completeStage(successMessage: successMessage(for: .gravitySplit, problem: problem))
        }
    }

    func resetGravitySplit() {
        guard currentStage == .gravitySplit, let problem = currentProblem else { return }
        gravitySplitState = GravitySplitState(problem: problem)
        gravitySplitNeutralRoll = nil
    }

    func completeGravitySplitForUITest() {
        guard featureFlags.testModeEnabled,
              currentStage == .gravitySplit,
              let problem = currentProblem else { return }

        var state = GravitySplitState(problem: problem)
        state.adjustLeft(by: problem.decompositionA)
        state.adjustRight(by: problem.decompositionB)
        gravitySplitState = state
        completeStage(successMessage: successMessage(for: .gravitySplit, problem: problem))
    }

    private func validateEquation(for problem: SliceProblem) -> Bool {
        guard let left = Int(equationLeftInput), let right = Int(equationRightInput) else { return false }
        return left >= 0 && right >= 0 && left + right == problem.target
    }

    private func completeStage(successMessage: String) {
        guard pendingStageAdvanceTask == nil else { return }

        let completedStage = currentStage
        if completedStage == .transfer { problemTransferCompleted = true }
        completedStageIDs.insert(completedStage.rawValue)
        feedbackMessage = successMessage
        speechService.speak(successMessage, enabled: featureFlags.audioEnabled)

        let next = resolvedNextStage(after: completedStage)
        recordStageTransition(from: completedStage, to: next)

        // A problem is complete when the next stage is .done (the last meaningful
        // stage has been cleared). This handles all paths: with/without transfer,
        // with/without bond match.
        let isProblemComplete = next == .done
        if isProblemComplete {
            recordProblemCompletion(transferCorrect: problemTransferCompleted)
            if completedStage == .bondMatch {
                hapticsService.bondMatchComplete(enabled: featureFlags.hapticsEnabled)
            } else {
                hapticsService.success(enabled: featureFlags.hapticsEnabled)
            }
        } else {
            hapticsService.stageSuccess(enabled: featureFlags.hapticsEnabled)
        }
        // Show the celebration overlay then advance the stage.
        // The entire transition (showCelebration reset + stage advance + next-stage prep)
        // is deferred into the Task so the overlay has time to render and animate.
        // celebrationDuration is injected — unit tests pass 0 to skip the wait.
        showCelebration = true
        let transitionToken = UUID()
        pendingStageAdvanceToken = transitionToken
        pendingStageAdvanceTask = Task { @MainActor in
            defer {
                if pendingStageAdvanceToken == transitionToken {
                    pendingStageAdvanceToken = nil
                    pendingStageAdvanceTask = nil
                }
            }
            try? await Task.sleep(for: .seconds(celebrationDuration))
            guard !Task.isCancelled, activityProfileIDProvider() == activityProfileID, pendingStageAdvanceToken == transitionToken, currentStage == completedStage else { return }
            showCelebration = false
            currentStage = next
            currentProblemState.stage = next
            if next == .done {
                advanceProblemOrFinishSession()
            } else {
                prepareForStage(next)
            }
        }
    }

    private func cancelPendingStageAdvance() {
        pendingStageAdvanceTask?.cancel()
        pendingStageAdvanceTask = nil
        pendingStageAdvanceToken = nil
        showCelebration = false
    }

    private func prepareForStage(_ stage: SliceStage) {
        currentProblemState.attempts = 0
        currentProblemState.isCorrect = false
        switch stage {
        case .storyAnchor:
            break
        case .pictorial:
            if let problem = currentProblem {
                bondMatchState = BondMatchState(
                    target: problem.target,
                    pairs: BondMatchState.makePairs(for: problem.target)
                )
                logBondMatchTelemetry("bond_match_started", extra: [
                    "target": String(problem.target),
                    "pair_count": String(bondMatchState?.pairs.count ?? 0),
                    "entry_stage": SliceStage.pictorial.rawValue
                ])
            }
        case .abstract:
            bondMatchState = nil
            equationLeftInput = ""
            equationRightInput = ""
        case .transfer:
            transferLeftCount = 0
            transferRightCount = 0
        case .gravitySplit:
            if let problem = currentProblem {
                gravitySplitState = GravitySplitState(problem: problem)
                gravitySplitNeutralRoll = nil   // re-calibrate on first tilt after stage entry
            }
        case .sumSprint:
            bondMatchState = nil
            gravitySplitState = nil
            if let problem = currentProblem {
                let burst = SumSprintBurstState.make(for: problem)
                sumSprintBurstState = burst
                try? telemetryWriter.append(
                    SliceEvent(type: .sumSprintStarted, payload: [
                        "problem_id": problem.id.uuidString,
                        "target": String(problem.target),
                        "card_count": String(burst.cards.count)
                    ])
                )
                try? telemetryWriter.append(
                    SliceEvent(type: .sumSprintCardShown, payload: [
                        "problem_id": problem.id.uuidString,
                        "card_count": String(burst.cards.count),
                        "pair_count": String(burst.totalPairs)
                    ])
                )
            }
        case .bondMatch:
            if let problem = currentProblem {
                bondMatchState = BondMatchState(
                    target: problem.target,
                    pairs: BondMatchState.makePairs(for: problem.target)
                )
                logBondMatchTelemetry("bond_match_started", extra: [
                    "target": String(problem.target),
                    "pair_count": String(bondMatchState?.pairs.count ?? 0),
                    "entry_stage": SliceStage.bondMatch.rawValue
                ])
            }
        case .concrete, .done:
            break
        }
        feedbackMessage = promptForCurrentStage()
        speechService.speak(feedbackMessage, enabled: featureFlags.audioEnabled)
    }

    private func advanceProblemOrFinishSession() {
        let elapsed = Date.now.timeIntervalSince(sessionStartedAt)
        let timeCapReached = elapsed >= sessionTimeLimitSeconds
        if currentProblemIndex + 1 < problems.count && !timeCapReached {
            currentProblemIndex += 1
            if !problemThemes.isEmpty {
                activeTheme = problemThemes[currentProblemIndex % problemThemes.count]
            }
            currentStage = initialStageForCurrentRoute()
            currentProblemState = ProblemState(stage: currentStage)
            problemResponseCount = 0
            problemErrorCount = 0
            problemTransferCompleted = false
            concreteWarmCount = 0
            concreteAccentCount = 0
            splitLeftCount = 0
            equationLeftInput = ""
            equationRightInput = ""
            transferLeftCount = 0
            transferRightCount = 0
            bondMatchState = nil
            gravitySplitState = nil
            gravitySplitNeutralRoll = nil
            sumSprintBurstState = nil
            problemStartedAt = .now
            feedbackMessage = promptForCurrentStage()
            speechService.speak(feedbackMessage, enabled: featureFlags.audioEnabled)
            logProblemPresented()
        } else {
            endSession()
        }
    }

    private func endSession() {
        if !isStandaloneFinale { progressStore?.clearCheckpoint(for: "make-break") }
        currentSession.endedAt = .now
        let digest = buildDigest()
        try? telemetryWriter.finishSession(session: currentSession, digest: digest, themeId: sessionThemeID ?? featureFlags.selectedThemeId)
        let summary = SessionSummaryDraft(
            sessionId: currentSession.sessionId.uuidString,
            startedAt: currentSession.startedAt,
            endedAt: currentSession.endedAt ?? .now,
            objectiveTitle: digest.objectiveTitle,
            problemsCompleted: digest.problemsCompleted,
            firstAttemptAccuracy: digest.firstAttemptAccuracy,
            transferCorrectCount: digest.transferCorrectCount,
            medianLatencyMs: digest.medianLatencyMs,
            nextTargetHint: digest.nextTargetHint,
            exportFileName: "swiftdata://session/\(currentSession.sessionId.uuidString)"
        )
        saveSummary(summary)
        onActivityResult?(ActivityResult(id: currentSession.sessionId.uuidString, activityID: "make-break", title: "Make & Break", startedAt: currentSession.startedAt, attempts: itemAttempts, completedStageIDs: completedStageIDs.sorted(), profileID: activityProfileID, contentVersion: 1))
        onSessionComplete?(summary)
        completedSummary = summary
        feedbackMessage = activeTheme.sessionEndPhrase()
        route = .sessionSummary
    }

    private func buildDigest() -> ParentDigest {
        let completed = currentSession.problems.count
        let firstTryCount = currentSession.problems.filter(\.firstTryCorrect).count
        let transferCorrect = currentSession.problems.filter(\.transferCorrect).count
        let latencies = currentSession.problems.compactMap { problem -> Int? in
            guard let event = problem.events.first(where: { $0.type == .problemCompleted }),
                  let ms = Int(event.payload["time_ms"] ?? "") else { return nil }
            return ms
        }
        let sorted = latencies.sorted()
        let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        let accuracy = completed == 0 ? 0 : Double(firstTryCount) / Double(completed)

        return ParentDigest(
            objectiveTitle: "Make & Break up to \(config.parentTargetCap)",
            firstAttemptAccuracy: accuracy,
            medianLatencyMs: median,
            problemsCompleted: completed,
            transferCorrectCount: transferCorrect,
            nextTargetHint: nextHint(accuracy: accuracy, transferCorrect: transferCorrect, completed: completed)
        )
    }

    private func nextHint(accuracy: Double, transferCorrect: Int, completed: Int) -> String {
        guard completed > 0 else {
            return "Complete a session to see personalised recommendations here."
        }
        let transferRate = Double(transferCorrect) / Double(completed)
        // Transfer success much lower than overall accuracy → abstract-to-concrete
        // connection isn't formed yet; suggest home reinforcement
        if transferRate < accuracy - 0.3 {
            return "Your child found the reverse (equation → counters) harder. Try this at home: write '3 + 4 =' on paper and ask them to show it with grapes or blocks."
        }
        if accuracy < 0.5 {
            return "The concept is still new. Keep sessions short, use a small set of physical objects at home, and don't rush to the written equation."
        }
        if accuracy < 0.7 {
            return "Repeat the same range with spoken prompts. At home, practise splitting groups of 4–12 objects into two parts and counting each."
        }
        if accuracy < 0.9 {
            return "Solid progress! Try increasing to 7–8 problems next session when they seem relaxed."
        }
        return "Excellent mastery. Try a slightly larger target cap or introduce writing the equation on paper first before using the app."
    }

    private func logProblemPresented() {
        guard let currentProblem else { return }
        try? telemetryWriter.append(
            SliceEvent(
                type: .problemPresented,
                payload: [
                    "problem_id": currentProblem.id.uuidString,
                    "target": String(currentProblem.target),
                    "stage": currentStage.rawValue,
                    "difficulty_tag": currentProblem.skillTag
                ]
            )
        )
    }

    private func recordInteraction(action: String, value: Int) {
        guard let currentProblem else { return }
        try? telemetryWriter.append(
            SliceEvent(
                type: .interaction,
                payload: [
                    "problem_id": currentProblem.id.uuidString,
                    "action": action,
                    "value": String(value),
                    "stage": currentStage.rawValue
                ]
            )
        )
    }

    private func recordStageTransition(from: SliceStage, to: SliceStage) {
        guard let currentProblem else { return }
        try? telemetryWriter.append(
            SliceEvent(
                type: .stageTransition,
                payload: [
                    "problem_id": currentProblem.id.uuidString,
                    "from": from.rawValue,
                    "to": to.rawValue,
                    "decomposition_a": String(currentProblem.decompositionA),
                    "decomposition_b": String(currentProblem.decompositionB),
                    "entered_left": equationLeftInput,
                    "entered_right": equationRightInput
                ]
            )
        )
    }

    private func recordItemAttempt(correct: Bool, response: String, propertyID: String? = nil, outcomeOverride: ItemAttemptOutcome? = nil) {
        guard let problem = currentProblem else { return }
        let entityID = "whole-\(problem.target)"
        let supported = itemAttempts.contains { $0.entityID == entityID && $0.stageID == currentStage.rawValue && ($0.outcome == .incorrect || $0.outcome == .help) }
        let attempt = ItemAttempt(activityID: "make-break", conceptID: "number-bonds", entityID: entityID, propertyID: propertyID ?? currentStage.rawValue, stageID: currentStage.rawValue, outcome: outcomeOverride ?? (correct ? (supported ? .supportedCorrect : .independentCorrect) : .incorrect), response: response, profileID: activityProfileID, sessionID: currentSession.sessionId.uuidString, contentVersion: 1)
        itemAttempts.append(attempt)
        onItemAttempt?(attempt, currentSession.sessionId.uuidString)
    }

    private func recordProblemCompletion(transferCorrect: Bool) {
        guard let currentProblem else { return }
        let elapsedMs = Int(Date.now.timeIntervalSince(problemStartedAt) * 1000)
        currentProblemState.timeSpentMs = elapsedMs
        let problemSession = ProblemSession(
            problemId: currentProblem.id,
            givenAt: problemStartedAt,
            events: [
                SliceEvent(
                    type: .problemCompleted,
                    payload: [
                        "problem_id": currentProblem.id.uuidString,
                        "attempts": String(problemResponseCount),
                        "time_ms": String(elapsedMs),
                        "transfer_correct": String(transferCorrect)
                    ]
                )
            ],
            firstTryCorrect: problemResponseCount > 0 && problemErrorCount == 0,
            attemptCount: problemResponseCount,
            retryCount: problemErrorCount,
            transferCorrect: transferCorrect
        )
        currentSession.problems.append(problemSession)
        if let event = problemSession.events.first {
            try? telemetryWriter.append(event)
        }
    }

    private func promptForCurrentStage() -> String {
        guard let currentProblem else { return "Start a session to play." }
        switch currentStage {
        case .storyAnchor:
            return currentStoryPrompt?.spokenIntro ?? activeTheme.sessionStartFeedback()
        case .concrete:
            return activeTheme.concretePrompt(target: currentProblem.target)
        case .pictorial, .bondMatch:
            if let prompt = currentNumberStoryPrompt {
                return NumberStoryStageVocabulary.vocabulary(for: prompt, stage: .bondBlast).instruction
            }
            return "Bond Blast! Match the pairs that make \(currentProblem.target)!"
        case .sumSprint:
            if let prompt = currentNumberStoryPrompt {
                let vocabulary = NumberStoryStageVocabulary.vocabulary(for: prompt, stage: .sumSprint)
                if let burst = sumSprintBurstState {
                    return "\(vocabulary.instruction) Matches \(burst.progressLabel)."
                }
                return vocabulary.instruction
            }
            if let burst = sumSprintBurstState {
                return "Sum Sprint. Match each sum sentence to its total: \(burst.progressLabel) pairs found."
            }
            return "Sum Sprint. Match each sum sentence to its total, then finish with Bond Blast."
        case .abstract:
            return activeTheme.abstractPrompt()
        case .transfer:
            return TransferEquationCopy(problem: currentProblem).instruction
        case .gravitySplit:
            if let prompt = currentNumberStoryPrompt {
                return NumberStoryStageVocabulary.vocabulary(for: prompt, stage: .gravitySplit).instruction
            }
            return "Use plus and minus to split \(currentProblem.target) into two parts."
        case .done:
            return "Nice work."
        }
    }

    private func resolvedNextStage(after stage: SliceStage) -> SliceStage {
        let candidate = SliceStateMachine.nextStage(after: stage, success: true, routeMode: routeMode)
        guard let problem = currentProblem else { return candidate }

        let hasBondPairs = !BondMatchState.makePairs(for: problem.target).isEmpty
        guard !hasBondPairs else { return candidate }

        switch candidate {
        case .pictorial:
            return .abstract
        case .bondMatch:
            return .done
        default:
            return candidate
        }
    }

    private func successMessage(for stage: SliceStage, problem: SliceProblem) -> String {
        if stage == .storyAnchor, let currentStoryPrompt {
            return currentStoryPrompt.successLine
        }
        if stage == .sumSprint {
            if let prompt = currentNumberStoryPrompt {
                return "Nice match. Now make pairs for \(prompt.target) \(prompt.objectNoun)."
            }
            return "Nice match. Now finish with Bond Blast for \(problem.target)."
        }
        return activeTheme.stageSuccessPhrase(for: stage, target: problem.target)
    }

    private func feedbackMessageForFailure(stage: SliceStage, problem: SliceProblem) -> String {
        let attempts = currentProblemState.attempts
        switch stage {
        case .storyAnchor:
            return currentStoryPrompt?.spokenIntro ?? activeTheme.sessionStartFeedback()
        case .concrete:
            if attempts == 1 {
                return "Keep counting. Make exactly \(problem.target)."
            } else if attempts == 2 {
                return "You have \(concreteCount). How many more do you need to make \(problem.target)?"
            } else {
                return "Try tapping the \(activeTheme.counterNoun) one by one until you reach \(problem.target)."
            }
        case .pictorial, .bondMatch:
            if let prompt = currentNumberStoryPrompt {
                return "Try another pair that makes \(prompt.target) \(prompt.objectNoun)."
            }
            return "Try another pair. Look for two numbers that add up to \(problem.target)."
        case .abstract:
            if attempts == 1 {
                return "Use two numbers that add up to \(problem.target)."
            } else if attempts == 2 {
                return "Try \(problem.decompositionA) and \(problem.decompositionB). What do they add up to?"
            } else {
                return "Type \(problem.decompositionA) on the left and \(problem.decompositionB) on the right."
            }
        case .transfer:
            let copy = TransferEquationCopy(problem: problem)
            if attempts == 1 {
                return "Keep rebuilding: \(copy.left) on the left and \(copy.right) on the right."
            } else if attempts == 2 {
                return "Use the exact equation you wrote: \(copy.left) + \(copy.right) = \(copy.target)."
            } else {
                return "Tap counters to rebuild \(copy.left) on the left and \(copy.right) on the right."
            }
        case .gravitySplit:
            if let prompt = currentNumberStoryPrompt {
                return "Keep building the split. Put \(prompt.leftPart) in \(prompt.leftContainer) and \(prompt.rightPart) in \(prompt.rightContainer)."
            }
            return "Keep building the split. Put \(problem.decompositionA) on one side and \(problem.decompositionB) on the other."
        case .sumSprint:
            if let prompt = currentNumberStoryPrompt {
                return "Keep matching story sentences for \(prompt.target) \(prompt.objectNoun)."
            }
            return "Keep matching sum sentences before Bond Blast."
        case .done:
            return "Try again."
        }
    }

    private func logBondMatchTelemetry(_ action: String, extra: [String: String]) {
        guard let currentProblem else { return }
        var payload = extra
        payload["problem_id"] = currentProblem.id.uuidString
        payload["action"] = action
        payload["stage"] = currentStage.rawValue
        try? telemetryWriter.append(
            SliceEvent(type: .interaction, payload: payload)
        )
    }

    private func appendDigit(to string: String, digit: Int) -> String {
        let candidate = (string + String(digit)).prefix(2)
        let numeric = Int(candidate) ?? 0
        return numeric > 20 ? string : String(candidate)
    }

    private func setConcreteTotal(_ total: Int) {
        let maxTotal = currentProblem?.target ?? 10
        let clamped = min(max(total, 0), maxTotal)
        if maxTotal > 20 {
            concreteWarmCount = clamped
            concreteAccentCount = 0
            recordInteraction(action: "place", value: concreteCount)
            #if targetEnvironment(simulator)
            print("[Mather][concrete] warm=\(concreteWarmCount) accent=\(concreteAccentCount) total=\(concreteCount)")
            #endif
            return
        }
        concreteWarmCount = min(clamped, 10)
        concreteAccentCount = max(clamped - concreteWarmCount, 0)
        recordInteraction(action: "place", value: concreteCount)
        #if targetEnvironment(simulator)
        print("[Mather][concrete] warm=\(concreteWarmCount) accent=\(concreteAccentCount) total=\(concreteCount)")
        #endif
    }

    private var isBondBlastStage: Bool {
        if featureFlags.makeBreakLoopV2Enabled {
            return currentStage == .bondMatch
        }
        return currentStage == .pictorial || currentStage == .bondMatch
    }

    private var routeMode: SliceRouteMode {
        if featureFlags.makeBreakLoopV2Enabled {
            return .makeBreakLoopV2
        }
        let isLastProblem = currentProblemIndex + 1 >= problems.count
        return .legacy(
            showTransfer: config.showTransfer,
            showGravitySplit: featureFlags.vs1GravitySplitEnabled,
            showBondMatch: featureFlags.vs1BondMatchEnabled && isLastProblem
        )
    }

    private func initialStageForCurrentRoute() -> SliceStage {
        initialStageOverride ?? (featureFlags.makeBreakLoopV2Enabled ? .storyAnchor : .concrete)
    }

}

enum EquationSide: String {
    case left
    case right
}

enum ConcreteGroup {
    case warm
    case accent
}

enum TransferSide {
    case left
    case right
}
