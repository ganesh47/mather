import CoreGraphics
import Foundation

struct GameplayStageNavigationState: Codable, Equatable {
    var activeStageIndex: Int
    var stageResults: [GameplayStageResult]
    var startedAt: Date
    var currentStageStartedAt: Date
    var stageAttemptNonce: Int

    init(
        activeStageIndex: Int = 0,
        stageResults: [GameplayStageResult] = [],
        startedAt: Date = Date(),
        currentStageStartedAt: Date = Date(),
        stageAttemptNonce: Int = 0
    ) {
        self.activeStageIndex = max(0, activeStageIndex)
        self.stageResults = stageResults
        self.startedAt = startedAt
        self.currentStageStartedAt = currentStageStartedAt
        self.stageAttemptNonce = max(0, stageAttemptNonce)
    }

    func activeStage(in thread: GameplayThreadDefinition) -> GameplayStageDefinition? {
        guard thread.stages.indices.contains(activeStageIndex) else { return nil }
        return thread.stages[activeStageIndex]
    }

    func progressFraction(for thread: GameplayThreadDefinition) -> Double {
        guard !thread.stages.isEmpty else { return 1 }
        return Double(min(activeStageIndex + 1, thread.stages.count)) / Double(thread.stages.count)
    }

    var canGoBack: Bool { activeStageIndex > 0 }

    var stageAttemptID: String { "stage-attempt-\(activeStageIndex)-\(stageAttemptNonce)" }

    func isComplete(for thread: GameplayThreadDefinition) -> Bool {
        guard !thread.stages.isEmpty else { return true }
        let completedStageIDs = Set(stageResults.map(\.stageID))
        return thread.stages.allSatisfy { completedStageIDs.contains($0.id) }
    }

    func summary() -> GameplayScoreSummary {
        GameplayScoreSummary.summarize(stageResults)
    }

    mutating func goBack(now: Date = Date()) {
        guard activeStageIndex > 0 else { return }
        activeStageIndex -= 1
        currentStageStartedAt = now
        stageAttemptNonce += 1
    }

    mutating func retryCurrentStage(in thread: GameplayThreadDefinition? = nil, now: Date = Date()) {
        if let thread, isComplete(for: thread) {
            activeStageIndex = max(thread.stages.count - 1, 0)
        }
        if let thread, let stage = activeStage(in: thread) {
            stageResults.removeAll { $0.stageID == stage.id }
        }
        currentStageStartedAt = now
        stageAttemptNonce += 1
    }

    mutating func completeCurrentStage(
        thread: GameplayThreadDefinition,
        correctCount: Int,
        mistakeCount: Int,
        hintsUsed: Int = 0,
        now: Date = Date()
    ) {
        guard let stage = activeStage(in: thread) else { return }
        let result = GameplayStageResult(
            id: "\(stage.id)-\(Int(now.timeIntervalSince1970))",
            stageID: stage.id,
            correctCount: max(0, correctCount),
            mistakeCount: max(0, mistakeCount),
            hintsUsed: max(0, hintsUsed),
            durationSeconds: max(0, now.timeIntervalSince(currentStageStartedAt)),
            completedAt: now
        )
        stageResults.removeAll { $0.stageID == stage.id }
        stageResults.append(result)
        if activeStageIndex < thread.stages.count - 1 {
            activeStageIndex += 1
            currentStageStartedAt = now
            stageAttemptNonce += 1
        }
    }
}

struct GameplayDisplayItem: Identifiable, Codable, Equatable, Hashable {
    enum Presentation: Codable, Equatable, Hashable {
        case visualWithTitle
        case visualOnly
        case titleOnly
    }

    let id: String
    let entityID: String
    let title: String
    let subtitle: String
    let visualKey: String?
    let visualAssetName: String?
    let visualShapeKey: String?
    let presentation: Presentation

    init(
        id: String,
        entityID: String,
        title: String,
        subtitle: String,
        visualKey: String?,
        visualAssetName: String?,
        visualShapeKey: String?,
        presentation: Presentation = .visualWithTitle
    ) {
        self.id = id
        self.entityID = entityID
        self.title = title
        self.subtitle = subtitle
        self.visualKey = visualKey
        self.visualAssetName = visualAssetName
        self.visualShapeKey = visualShapeKey
        self.presentation = presentation
    }

    var spokenText: String {
        [title, subtitle].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    var isFruitCard: Bool { entityID.hasPrefix("fruit-") }

    var electronicsArtworkKey: ElectronicsArtworkKey? {
        ElectronicsArtworkKey(entityID: entityID)
    }

    var discoveryPrompt: String {
        isFruitCard ? "Spot the color, say the flavor, then tap I spotted it!" : "Tap the card, say one clue, then try the next one."
    }
}

enum ElectronicsArtworkKey: String, CaseIterable, Equatable, Hashable {
    case battery
    case bulb
    case wire
    case switchControl
    case closedCircuit
    case openCircuit
    case safeCircuit
    case outletSafety

    init?(entityID: String) {
        switch entityID {
        case "electronics-battery":
            self = .battery
        case "electronics-bulb":
            self = .bulb
        case "electronics-wire":
            self = .wire
        case "electronics-switch":
            self = .switchControl
        case "electronics-closed-circuit":
            self = .closedCircuit
        case "electronics-open-circuit":
            self = .openCircuit
        case "electronics-safe-circuit":
            self = .safeCircuit
        case "electronics-outlet-safety":
            self = .outletSafety
        default:
            return nil
        }
    }
}

struct GameplayMatchPair: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let left: GameplayDisplayItem
    let right: GameplayDisplayItem
}

enum GameplayMatchCardState: Equatable {
    case idle
    case selected
    case inspected
    case matched
    case justMatched
}

struct GameplayMultipleChoiceQuestion: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let prompt: String
    let answer: GameplayDisplayItem
    let choices: [GameplayDisplayItem]

    func isCorrect(_ choice: GameplayDisplayItem) -> Bool {
        choice.entityID == answer.entityID && choice.title == answer.title
    }
}

struct GameplayStageEvidence: Codable, Equatable {
    let activityID: String
    let stageID: String
    let items: [GameplayRoundItem]
    var attempts: [ItemAttempt] = []
    var supportedItemIDs: Set<String> = []

    init(thread: GameplayThreadDefinition, round: GameplayRoundDefinition) {
        activityID = thread.id
        stageID = round.stageID
        items = round.items
    }

    mutating func record(itemID: String, outcome: ItemAttemptOutcome, response: String? = nil, at date: Date = Date()) {
        guard let item = items.first(where: { $0.id == itemID }) else { return }
        let effective = outcome == .independentCorrect && supportedItemIDs.contains(itemID) ? ItemAttemptOutcome.supportedCorrect : outcome
        if effective == .incorrect || effective == .help { supportedItemIDs.insert(itemID) }
        attempts.append(ItemAttempt(activityID: activityID, conceptID: item.propertyTypeID ?? activityID, entityID: item.entityID,
            propertyID: item.propertyID, stageID: stageID, outcome: effective, response: response, occurredAt: date))
    }
}

struct GameplayFlashcardStageViewModel: Codable, Equatable {
    let cards: [GameplayDisplayItem]
    var activeIndex: Int = 0
    var exposureCount: Int = 0
    var spottedCardIDs: Set<String> = []
    var evidence: GameplayStageEvidence

    init(thread: GameplayThreadDefinition, round: GameplayRoundDefinition) {
        self.cards = GameplayStageContentBuilder.flashcards(thread: thread, round: round)
        self.evidence = GameplayStageEvidence(thread: thread, round: round)
    }

    var activeCard: GameplayDisplayItem? {
        guard cards.indices.contains(activeIndex) else { return nil }
        return cards[activeIndex]
    }

    var isLastCard: Bool { activeIndex >= max(cards.count - 1, 0) }

    var progressText: String {
        guard !cards.isEmpty else { return "0 of 0" }
        return "\(activeIndex + 1) of \(cards.count)"
    }

    var listenAgainAccessibilityLabel: String {
        guard let activeCard else { return "Listen again" }
        return "Listen again to \(activeCard.title)"
    }

    var activeDiscoveryPrompt: String {
        activeCard?.discoveryPrompt ?? "Tap the card, say one clue, then try the next one."
    }

    var spottedActiveCard: Bool {
        guard let activeCard else { return false }
        return spottedCardIDs.contains(activeCard.id)
    }

    var spottedFeedbackText: String {
        guard let activeCard else { return "Clue spotted!" }
        return activeCard.isFruitCard ? "Flavor badge unlocked for \(activeCard.title)!" : "Clue spotted for \(activeCard.title)!"
    }

    mutating func markActiveCardSpotted() {
        guard let activeCard else { return }
        spottedCardIDs.insert(activeCard.id)
        markExposure()
    }

    mutating func markExposure() {
        exposureCount += 1
        if let card = activeCard, let item = evidence.items.first(where: { $0.entityID == card.entityID }) {
            evidence.record(itemID: item.id, outcome: .exposure)
        }
    }

    mutating func advance() -> Bool {
        guard !isLastCard else { return true }
        activeIndex += 1
        return false
    }
}

struct GameplayMatchStageViewModel: Codable, Equatable {
    let pairs: [GameplayMatchPair]
    let mode: GameplayStageKind
    let turnItemCount: Int
    let seed: UInt64
    var selectedLeftID: String?
    var inspectedItemID: String?
    var revealedRightIDs: Set<String> = []
    var matchedPairIDs: Set<String> = []
    var lastMatchedPairID: String?
    var mismatchCount = 0
    var hintCount = 0
    var activeTurnIndex = 0
    var evidence: GameplayStageEvidence
    var helpText: String?
    var helpedRightID: String?
    let explanationsByItemID: [String: String]

    init(thread: GameplayThreadDefinition, round: GameplayRoundDefinition, mode: GameplayStageKind, turnItemCount: Int? = nil) {
        self.pairs = GameplayStageContentBuilder.turnFriendlyOrder(
            GameplayStageContentBuilder.matchPairs(thread: thread, round: round),
            turnItemCount: turnItemCount ?? Self.defaultTurnItemCount(for: mode, itemCount: round.items.count),
            seed: round.seed
        )
        self.mode = mode
        self.explanationsByItemID = Dictionary(uniqueKeysWithValues: round.items.map { item in
            let entity = thread.entities.first { $0.id == item.entityID }
            let property = entity?.properties.first { $0.id == item.propertyID }
            return (item.id, property?.explanation ?? entity?.summary ?? "")
        })
        self.evidence = GameplayStageEvidence(thread: thread, round: round)
        self.turnItemCount = max(1, turnItemCount ?? Self.defaultTurnItemCount(for: mode, itemCount: round.items.count))
        self.seed = round.seed
    }

    var correctCount: Int { matchedPairIDs.count }
    var isComplete: Bool { !pairs.isEmpty && matchedPairIDs.count == pairs.count }
    var turnCount: Int { max(1, Int(ceil(Double(max(pairs.count, 1)) / Double(turnItemCount)))) }
    var turnProgressText: String { "Round \(min(activeTurnIndex + 1, turnCount)) of \(turnCount)" }
    var matchedProgressText: String {
        if pairs.isEmpty { return "No matches yet" }
        return "\(correctCount) of \(pairs.count) pairs matched"
    }
    var turnGuidanceText: String {
        if isComplete { return "All matches found. Tap Finish stage." }
        if canAdvanceTurn { return "This round is done. Tap Next round." }
        if lastMatchedPairID != nil { return "Nice match. Pick another card." }
        if selectedLeftID == nil { return "Pick a card. Then find its match." }
        return "Now tap the card that goes with it."
    }
    var finishRequirementText: String {
        let remaining = max(pairs.count - correctCount, 0)
        if remaining == 0 { return "All matches found" }
        if remaining == 1 { return "Find 1 more match" }
        return "Find \(remaining) more matches"
    }
    var currentRoundRequirementText: String {
        let remaining = activePairs.filter { !matchedPairIDs.contains($0.id) }.count
        if remaining == 0 { return isComplete ? "Ready to finish" : "Ready for next round" }
        if remaining == 1 { return "1 pair left this round" }
        return "\(remaining) pairs left this round"
    }
    var activePairs: [GameplayMatchPair] {
        let start = activeTurnIndex * turnItemCount
        guard pairs.indices.contains(start) else { return [] }
        let end = min(start + turnItemCount, pairs.count)
        return Array(pairs[start..<end])
    }
    var shuffledRights: [GameplayDisplayItem] {
        GameplayStageContentBuilder.sortedRights(activePairs, seed: seed &+ UInt64(activeTurnIndex * 97))
    }
    var isTurnComplete: Bool {
        !activePairs.isEmpty && activePairs.allSatisfy { matchedPairIDs.contains($0.id) }
    }
    var canAdvanceTurn: Bool { isTurnComplete && !isComplete }
    var inspectedItem: GameplayDisplayItem? {
        guard let inspectedItemID else { return nil }
        return (activePairs.map(\.left) + activePairs.map(\.right)).first { $0.id == inspectedItemID }
    }

    func accessibilityLabel(for item: GameplayDisplayItem, side: GameplayMatchSide) -> String {
        let role = side == .left ? "prompt" : "answer"
        if side == .right && shouldConcealRight(item) {
            return "hidden \(role) card"
        }
        return [item.title, item.subtitle]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
            .withNonEmptyPrefix("\(role): ")
    }

    func shouldConcealRight(_ item: GameplayDisplayItem) -> Bool {
        guard mode == .flipMemory else { return false }
        guard !matchedPairIDs.contains(pairID(forRight: item)) else { return false }
        return !revealedRightIDs.contains(item.id) && inspectedItemID != item.id
    }

    func pairID(forRight item: GameplayDisplayItem) -> String {
        pairs.first(where: { $0.right.id == item.id })?.id ?? item.id
    }

    func cardState(forLeft pair: GameplayMatchPair) -> GameplayMatchCardState {
        if lastMatchedPairID == pair.id { return .justMatched }
        if matchedPairIDs.contains(pair.id) { return .matched }
        if selectedLeftID == pair.id { return .selected }
        if inspectedItemID == pair.left.id { return .inspected }
        return .idle
    }

    func cardState(forRight item: GameplayDisplayItem) -> GameplayMatchCardState {
        let pairID = pairID(forRight: item)
        if lastMatchedPairID == pairID { return .justMatched }
        if matchedPairIDs.contains(pairID) { return .matched }
        if inspectedItemID == item.id { return .inspected }
        return .idle
    }

    mutating func selectLeft(pairID: String) {
        guard activePairs.contains(where: { $0.id == pairID }), !matchedPairIDs.contains(pairID) else { return }
        if selectedLeftID != pairID { helpText = nil; helpedRightID = nil }
        selectedLeftID = pairID
        inspectedItemID = activePairs.first(where: { $0.id == pairID })?.left.id
        lastMatchedPairID = nil
    }

    mutating func inspect(_ item: GameplayDisplayItem) {
        inspectedItemID = inspectedItemID == item.id ? nil : item.id
        lastMatchedPairID = nil
        if mode == .flipMemory, activePairs.contains(where: { $0.right.id == item.id }) {
            if revealedRightIDs.contains(item.id), inspectedItemID == nil {
                revealedRightIDs.remove(item.id)
            } else {
                revealedRightIDs.insert(item.id)
            }
        }
    }

    mutating func chooseRight(_ right: GameplayDisplayItem) -> Bool {
        revealedRightIDs.insert(right.id)
        guard let selectedLeftID, let pair = activePairs.first(where: { $0.id == selectedLeftID }) else {
            inspect(right)
            return false
        }
        let correct = pair.right.id == right.id || pair.right.title.localizedCaseInsensitiveCompare(right.title) == .orderedSame
        evidence.record(itemID: pair.id, outcome: correct ? .independentCorrect : .incorrect, response: right.title)
        if correct {
            matchedPairIDs.insert(pair.id)
            lastMatchedPairID = pair.id
            self.selectedLeftID = nil
            inspectedItemID = right.id
            revealedRightIDs.insert(right.id)
        } else {
            mismatchCount += 1
            lastMatchedPairID = nil
            inspectedItemID = right.id
            revealedRightIDs = Set([right.id])
        }
        return correct
    }

    @discardableResult
    mutating func showHelp() -> String {
        let pair = activePairs.first { $0.id == selectedLeftID && !matchedPairIDs.contains($0.id) }
            ?? activePairs.first { !matchedPairIDs.contains($0.id) }
        guard let pair else { return "All matches found. Continue when ready." }
        selectLeft(pairID: pair.id)
        hintCount += 1
        evidence.record(itemID: pair.id, outcome: .help)
        revealedRightIDs.insert(pair.right.id)
        helpedRightID = pair.right.id
        helpText = "\(pair.left.title) goes with \(pair.right.title). \(explanationsByItemID[pair.id] ?? pair.right.subtitle)"
        return helpText ?? "Look at the highlighted match."
    }

    mutating func advanceTurn() {
        guard canAdvanceTurn else { return }
        activeTurnIndex = min(activeTurnIndex + 1, turnCount - 1)
        selectedLeftID = nil
        inspectedItemID = nil
        lastMatchedPairID = nil
        revealedRightIDs.removeAll()
        helpText = nil
        helpedRightID = nil
    }

    private static func defaultTurnItemCount(for mode: GameplayStageKind, itemCount: Int) -> Int {
        switch mode {
        case .easyMemory, .flipMemory:
            return min(max(itemCount, 1), 2)
        case .bondBlast:
            return min(max(itemCount, 1), 3)
        default:
            return max(itemCount, 1)
        }
    }
}

enum GameplayMatchSide {
    case left
    case right
}

struct GameplayMultipleChoiceStageViewModel: Codable, Equatable {
    let questions: [GameplayMultipleChoiceQuestion]
    var activeIndex = 0
    var selectedChoiceID: String?
    var selectedChoiceWasCorrect: Bool?
    var correctCount = 0
    var mistakeCount = 0
    var evidence: GameplayStageEvidence
    var helpText: String?
    var helpedChoiceID: String?
    let explanationsByItemID: [String: String]

    init(thread: GameplayThreadDefinition, round: GameplayRoundDefinition) {
        self.questions = GameplayStageContentBuilder.multipleChoiceQuestions(thread: thread, round: round)
        self.explanationsByItemID = Dictionary(uniqueKeysWithValues: round.items.map { item in
            let entity = thread.entities.first { $0.id == item.entityID }
            let property = entity?.properties.first { $0.id == item.propertyID }
            return ("quiz-" + item.id, property?.explanation ?? entity?.summary ?? "")
        })
        self.evidence = GameplayStageEvidence(thread: thread, round: round)
    }

    var activeQuestion: GameplayMultipleChoiceQuestion? {
        guard questions.indices.contains(activeIndex) else { return nil }
        return questions[activeIndex]
    }

    var isComplete: Bool { questions.isEmpty || activeIndex >= questions.count }

    var progressText: String {
        guard !questions.isEmpty else { return "0 of 0" }
        return "\(min(activeIndex + 1, questions.count)) of \(questions.count)"
    }

    var canAdvanceAfterCorrectChoice: Bool {
        selectedChoiceWasCorrect == true
    }

    func isSelected(_ choice: GameplayDisplayItem) -> Bool {
        selectedChoiceID == choice.id
    }

    func isSelectedCorrect(_ choice: GameplayDisplayItem) -> Bool {
        isSelected(choice) && selectedChoiceWasCorrect == true
    }

    func isSelectedIncorrect(_ choice: GameplayDisplayItem) -> Bool {
        isSelected(choice) && selectedChoiceWasCorrect == false
    }

    mutating func choose(_ choice: GameplayDisplayItem) -> Bool {
        guard let question = activeQuestion else { return false }
        if selectedChoiceWasCorrect == true {
            return question.isCorrect(choice)
        }
        selectedChoiceID = choice.id
        let correct = question.isCorrect(choice)
        selectedChoiceWasCorrect = correct
        evidence.record(itemID: String(question.id.dropFirst("quiz-".count)), outcome: correct ? .independentCorrect : .incorrect, response: choice.title)
        if correct {
            correctCount += 1
        } else {
            mistakeCount += 1
        }
        return correct
    }

    @discardableResult
    mutating func showHelp() -> String {
        guard let question = activeQuestion else { return "All done." }
        if canAdvanceAfterCorrectChoice { return question.answer.title + ". " + (explanationsByItemID[question.id] ?? "") }
        evidence.record(itemID: String(question.id.dropFirst("quiz-".count)), outcome: .help)
        helpedChoiceID = question.answer.id
        helpText = "\(question.prompt) \(question.answer.title). \(explanationsByItemID[question.id] ?? question.answer.subtitle)"
        return helpText ?? question.answer.spokenText
    }

    mutating func advanceAfterCorrectChoice() -> Bool {
        guard canAdvanceAfterCorrectChoice else { return false }
        activeIndex += 1
        helpText = nil
        helpedChoiceID = nil
        selectedChoiceID = nil
        selectedChoiceWasCorrect = nil
        return isComplete
    }
}

enum GameplayStageContentBuilder {
    static func flashcards(thread: GameplayThreadDefinition, round: GameplayRoundDefinition) -> [GameplayDisplayItem] {
        round.items.compactMap { item in
            guard let entity = thread.entities.first(where: { $0.id == item.entityID }) else { return nil }
            return GameplayDisplayItem(
                id: "\(item.id)-card",
                entityID: entity.id,
                title: entity.name,
                subtitle: [entity.summary, entity.properties.first?.explanation].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "),
                visualKey: entity.visualKey,
                visualAssetName: entity.visualAssetName,
                visualShapeKey: entity.visualShapeKey,
                presentation: .visualWithTitle
            )
        }
    }

    static func matchPairs(thread: GameplayThreadDefinition, round: GameplayRoundDefinition) -> [GameplayMatchPair] {
        round.items.compactMap { item in
            guard let entity = thread.entities.first(where: { $0.id == item.entityID }) else { return nil }
            let property = entity.properties.first { $0.id == item.propertyID } ?? entity.properties.first
            let recallPrompt = nameRecallPrompt(thread: thread, property: property, kind: round.kind)
            let visualNameMatch = usesVisualNameMatch(thread: thread, property: property, kind: round.kind)
            let visualPropertyPrompt = usesVisualPropertyPrompt(thread: thread, property: property, kind: round.kind)
            let left = GameplayDisplayItem(
                id: "\(item.id)-left",
                entityID: entity.id,
                title: recallPrompt ?? entity.name,
                subtitle: entity.summary,
                visualKey: entity.visualKey,
                visualAssetName: entity.visualAssetName,
                visualShapeKey: entity.visualShapeKey,
                presentation: visualNameMatch ? .visualOnly : .visualWithTitle
            )
            let right = GameplayDisplayItem(
                id: "\(item.id)-right",
                entityID: entity.id,
                title: rightTitle(entity: entity, property: property, visualNameMatch: visualNameMatch),
                subtitle: rightSubtitle(thread: thread, property: property, recallPrompt: recallPrompt, visualNameMatch: visualNameMatch),
                visualKey: visualNameMatch ? nil : visualKey(for: property, fallbackEntity: entity),
                visualAssetName: visualNameMatch ? nil : property?.visualAssetName,
                visualShapeKey: visualNameMatch ? nil : property?.visualShapeKey,
                presentation: rightPresentation(visualNameMatch: visualNameMatch, visualPropertyPrompt: visualPropertyPrompt)
            )
            return GameplayMatchPair(id: item.id, left: left, right: right)
        }
    }

    static func multipleChoiceQuestions(thread: GameplayThreadDefinition, round: GameplayRoundDefinition, choicesPerQuestion: Int = 4) -> [GameplayMultipleChoiceQuestion] {
        let pairs = matchPairs(thread: thread, round: round)
        return pairs.compactMap { pair in
            let item = round.items.first { $0.id == pair.id }
            let property = thread.entities.first { $0.id == item?.entityID }?.properties.first { $0.id == item?.propertyID }
            let candidateItems = thread.entities.flatMap { entity in
                entity.properties.filter { $0.typeID == property?.typeID }.map { candidate in
                    GameplayRoundItem(id: "choice-\(candidate.id)", entityID: entity.id, propertyID: candidate.id, propertyTypeID: candidate.typeID)
                }
            }
            let candidateRound = GameplayRoundDefinition(id: "choice-round-\(pair.id)", stageID: round.stageID,
                kind: round.kind, items: candidateItems, seed: round.seed)
            let candidates = matchPairs(thread: thread, round: candidateRound).map(\.right)
            let distractors = uniqued(candidates, excluding: pair.right).filter {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).localizedCaseInsensitiveCompare(pair.right.title.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame
            }
            let choices = deterministicOrder([pair.right] + Array(distractors.prefix(max(0, choicesPerQuestion - 1))), seed: stableSeed(pair.id))
            guard choices.count >= 2 else { return nil }
            return GameplayMultipleChoiceQuestion(
                id: "quiz-\(pair.id)",
                prompt: "\(thread.propertyTypes.first { $0.id == property?.typeID }?.prompt ?? "Find the match.") \(thread.entities.first { $0.id == item?.entityID }?.name ?? pair.left.title)",
                answer: pair.right,
                choices: choices
            )
        }
    }

    static func sortedRights(_ pairs: [GameplayMatchPair], seed: UInt64) -> [GameplayDisplayItem] {
        deterministicOrder(pairs.map(\.right), seed: seed)
    }

    static func turnFriendlyOrder(_ pairs: [GameplayMatchPair], turnItemCount: Int, seed: UInt64) -> [GameplayMatchPair] {
        let size = max(1, turnItemCount)
        var remaining = deterministicOrder(pairs, seed: seed &+ 31)
        var ordered: [GameplayMatchPair] = []
        while !remaining.isEmpty {
            var turn: [GameplayMatchPair] = []
            var usedEntities = Set<String>()
            var nextRemaining: [GameplayMatchPair] = []
            for pair in remaining {
                if turn.count < size && !usedEntities.contains(pair.left.entityID) {
                    turn.append(pair)
                    usedEntities.insert(pair.left.entityID)
                } else {
                    nextRemaining.append(pair)
                }
            }
            while turn.count < size, !nextRemaining.isEmpty {
                turn.append(nextRemaining.removeFirst())
            }
            ordered.append(contentsOf: turn)
            remaining = nextRemaining
        }
        return ordered
    }

    private static func propertyTypeTitle(_ id: String, in thread: GameplayThreadDefinition) -> String {
        thread.propertyTypesByID[id]?.displayName ?? id
    }

    private static func nameRecallPrompt(thread: GameplayThreadDefinition, property: GameplayProperty?, kind: GameplayStageKind) -> String? {
        guard property?.typeID == "name" || (kind == .easyMemory && thread.id == "countries" && property?.typeID == "flag") || (kind == .easyMemory && thread.id == "electronics" && property?.typeID == "part") else { return nil }
        switch thread.id {
        case "countries":
            return "Name this flag"
        case "electronics":
            return "Name this symbol"
        case "shapes":
            return "Name this shape"
        case "world-animals":
            return "Name this animal"
        case "world-birds":
            return "Name this bird"
        default:
            return nil
        }
    }

    private static func nameRecallSubtitle(thread: GameplayThreadDefinition) -> String {
        switch thread.id {
        case "countries":
            return "Country name"
        case "electronics":
            return "Part name"
        case "shapes":
            return "Shape name"
        case "world-animals":
            return "Animal name"
        case "world-birds":
            return "Bird name"
        default:
            return "Name"
        }
    }

    private static func usesVisualNameMatch(thread: GameplayThreadDefinition, property: GameplayProperty?, kind: GameplayStageKind) -> Bool {
        switch (thread.id, property?.typeID) {
        case ("countries", "flag"), ("electronics", "part"), ("world-animals", "name"), ("world-birds", "name"):
            return kind == .easyMemory
        case ("shapes", "name"):
            return kind == .easyMemory || kind == .bondBlast
        default:
            return false
        }
    }

    private static func usesVisualPropertyPrompt(thread: GameplayThreadDefinition, property: GameplayProperty?, kind: GameplayStageKind) -> Bool {
        kind != .easyMemory && thread.id == "countries" && property?.typeID == "flag"
    }

    private static func rightTitle(entity: GameplayEntity, property: GameplayProperty?, visualNameMatch: Bool) -> String {
        visualNameMatch ? entity.name : (property?.value ?? entity.name)
    }

    private static func rightSubtitle(thread: GameplayThreadDefinition, property: GameplayProperty?, recallPrompt: String?, visualNameMatch: Bool) -> String {
        guard let property else { return "Name" }
        if visualNameMatch { return nameRecallSubtitle(thread: thread) }
        if recallPrompt != nil { return nameRecallSubtitle(thread: thread) }
        return propertyTypeTitle(property.typeID, in: thread)
    }

    private static func rightPresentation(visualNameMatch: Bool, visualPropertyPrompt: Bool) -> GameplayDisplayItem.Presentation {
        if visualNameMatch { return .titleOnly }
        if visualPropertyPrompt { return .visualOnly }
        return .visualWithTitle
    }

    private static func visualKey(for property: GameplayProperty?, fallbackEntity entity: GameplayEntity) -> String? {
        guard let property else { return entity.visualKey }
        if property.typeID == "name", property.visualKey == nil || property.visualKey == "Aa" {
            return entity.visualKey
        }
        return property.visualKey
    }

    private static func uniqued(_ items: [GameplayDisplayItem], excluding answer: GameplayDisplayItem) -> [GameplayDisplayItem] {
        var seenIDs = Set([answer.id])
        var seenVisibleLabels = Set([visibleChoiceKey(answer)])
        var result: [GameplayDisplayItem] = []
        for item in items {
            let visibleKey = visibleChoiceKey(item)
            guard !seenIDs.contains(item.id), !seenVisibleLabels.contains(visibleKey) else { continue }
            seenIDs.insert(item.id)
            seenVisibleLabels.insert(visibleKey)
            result.append(item)
        }
        return result
    }

    private static func visibleChoiceKey(_ item: GameplayDisplayItem) -> String {
        item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func deterministicOrder<T: Identifiable>(_ items: [T], seed: UInt64) -> [T] where T.ID == String {
        items.sorted { stableSeed($0.id, seed: seed) < stableSeed($1.id, seed: seed) }
    }

    private static func stableSeed(_ id: String, seed: UInt64 = 0) -> UInt64 {
        var hash = 14_695_981_039_346_656_037 ^ seed
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }
}

private extension String {
    func withNonEmptyPrefix(_ prefix: String) -> String {
        isEmpty ? prefix.trimmingCharacters(in: .whitespacesAndNewlines) : prefix + self
    }
}

enum GameplayStageRenderSupport {
    static func cardMinimumWidth(availableWidth: CGFloat, compact: Bool) -> CGFloat {
        if compact { return max(132, min(168, (availableWidth - 40) / 2)) }
        return 180
    }

    static func touchTargetSize(compact: Bool) -> CGFloat {
        80
    }

    static func usesCompactStageLayout(width: CGFloat, height: CGFloat) -> Bool {
        width < 430 || height < 760
    }

    static func maximumContentWidth(compact: Bool) -> CGFloat {
        compact ? .infinity : 920
    }

    static func showsStagePrompt(kind: GameplayStageKind, compact: Bool) -> Bool {
        !(compact && kind == .easyMemory)
    }
}

/// A fixed round and its exact interaction state survive leaving the activity.
struct GameplayThreadCheckpoint: Codable, Equatable {
    // Bump when revoking a publisher trust policy. Missing legacy fields decode to nil.
    static let currentContentTrustEpoch = 1
    var contentTrustEpoch: Int? = currentContentTrustEpoch
    var navigation: GameplayStageNavigationState
    var round: GameplayRoundDefinition?
    var stageState: Data?
    var attempts: [ItemAttempt]
    var introductionIndex: Int
    var introductionFinished: Bool
    let sessionID: String
    let threadSnapshot: GameplayThreadDefinition
    let contentVersion: Int
    let assetURLs: [String: URL]
    var profileID: String? = nil

    func matches(thread: GameplayThreadDefinition) -> Bool {
        guard contentTrustEpoch == Self.currentContentTrustEpoch,
              thread.id == threadSnapshot.id, contentVersion > 0,
              let stage = navigation.activeStage(in: threadSnapshot), let round else { return false }
        guard stage.id == round.stageID, stage.kind == round.kind else { return false }
        return round.items.allSatisfy { item in
            guard let entity = threadSnapshot.entities.first(where: { $0.id == item.entityID }) else { return false }
            return item.propertyID == nil || entity.properties.contains { $0.id == item.propertyID }
        }
    }
}
