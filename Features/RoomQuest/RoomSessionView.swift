import SwiftUI

/// Top-level coordinator for a Room Quest session.
/// Routes between all `RoomPhase` states — from safety acknowledgement through
/// room phase to on-screen CPA stages and completion.
struct RoomSessionView: View {
    @Bindable var engine: RoomQuestEngine
    let vsEngine: VerticalSliceEngine

    @State private var pendingAbandonReason: String?

    var body: some View {
        ZStack {
            MatherTheme.background.ignoresSafeArea()
            phaseContent
        }
        .safeAreaInset(edge: .top, alignment: .trailing, spacing: 0) {
            sessionChromeOverlay
        }
        .alert("End Room Quest?", isPresented: abandonConfirmationBinding) {
            Button("Keep playing", role: .cancel) {
                pendingAbandonReason = nil
            }
            Button("End session", role: .destructive) {
                confirmAbandonSession()
            }
        } message: {
            Text("Progress in this Room Quest will be abandoned and you'll return home.")
        }
        .onAppear { engine.startSession() }
    }

    private var abandonConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingAbandonReason != nil },
            set: { isPresented in
                if !isPresented { pendingAbandonReason = nil }
            }
        )
    }

    private func requestAbandonSession(reason: String) {
        pendingAbandonReason = reason
    }

    private func confirmAbandonSession() {
        let reason = pendingAbandonReason ?? "parent_abort"
        pendingAbandonReason = nil
        engine.abandonSession(reason: reason)
    }

    /// Home / Pause chrome buttons overlaid on top of phases that don't manage their own chrome.
    @ViewBuilder
    private var sessionChromeOverlay: some View {
        switch engine.phase {

        case .safetyAck:
            // Parent-only screen — Home only (can't pause, session barely started)
            roomLightChromeButton(title: "Home", systemImage: "house.circle.fill", accessibilityID: "room-home-safetyack") {
                engine.onExitToHome?()
            }
            .padding(.horizontal, 16)

        case .setup, .onScreenPictorial, .onScreenAbstract, .onScreenTransfer:
            HStack(spacing: 12) {
                roomLightChromeButton(title: "Pause", systemImage: "pause.circle.fill", accessibilityID: "room-pause-session") {
                    engine.pauseSession()
                }
                roomLightChromeButton(title: "Home", systemImage: "house.circle.fill", accessibilityID: "room-home-session") {
                    requestAbandonSession(reason: "parent_home")
                }
            }
            .padding(24)

        case .routeNode:
            if let node = engine.currentRouteNode, case .station(_, _) = node.kind {
                EmptyView()
            } else {
                HStack(spacing: 12) {
                    roomLightChromeButton(title: "Pause", systemImage: "pause.circle.fill", accessibilityID: "room-pause-route") {
                        engine.pauseSession()
                    }
                    roomLightChromeButton(title: "Home", systemImage: "house.circle.fill", accessibilityID: "room-home-route") {
                        requestAbandonSession(reason: "parent_home")
                    }
                }
                .padding(24)
            }

        case .paused:
            roomLightChromeButton(title: "Home", systemImage: "house.circle.fill", accessibilityID: "room-home-paused") {
                requestAbandonSession(reason: "parent_home")
            }
            .padding(24)

        case .spot, .returning, .complete:
            // These views manage their own chrome buttons
            EmptyView()
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch engine.phase {
        case .safetyAck:
            SafetyAckView(engine: engine)

        case .setup:
            RoomSetupView(engine: engine)

        case .routeNode(let idx):
            RouteQuestNodeView(engine: engine, nodeIndex: idx, onRequestAbandon: { requestAbandonSession(reason: $0) })

        case .spot(let idx):
            SpotPromptView(engine: engine, spotIndex: idx, onRequestAbandon: { requestAbandonSession(reason: $0) })

        case .returning:
            ReturningView(engine: engine, onRequestAbandon: { requestAbandonSession(reason: $0) })

        case .onScreenPictorial:
            onScreenPictorialView

        case .onScreenAbstract:
            onScreenAbstractView

        case .onScreenTransfer:
            onScreenTransferView

        case .paused(let resumeTo):
            RoomPausedView(engine: engine, resumingTo: resumeTo, onRequestAbandon: { requestAbandonSession(reason: $0) })

        case .complete:
            RoomCompleteView(engine: engine, vsEngine: vsEngine)
        }
    }

    // MARK: - On-screen CPA views (reuse VS1 views)

    /// Compact token-collection recap shown at the top of every on-screen CPA stage.
    /// Bridges the physical room phase ("you picked up 3 and 5") to the abstract math work.
    @ViewBuilder
    private var roomContextBanner: some View {
        if let p = engine.problem {
            CardSurface {
                VStack(spacing: 4) {
                    Text("tokens you collected")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MatherTheme.cardSubtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                    HStack(spacing: 10) {
                        Spacer(minLength: 0)
                        Text(RoomQuestStationRole.redRocket.icon).font(.title2)
                        Text("\(p.decompositionA)")
                            .font(.title2.weight(.black))
                            .foregroundStyle(MatherTheme.warm)
                        Text("+")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(MatherTheme.cardSubtitle)
                        Text(RoomQuestStationRole.blueBubble.icon).font(.title2)
                        Text("\(p.decompositionB)")
                            .font(.title2.weight(.black))
                            .foregroundStyle(MatherTheme.accent)
                        Text("=")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(MatherTheme.cardSubtitle)
                        Text("\(p.target)")
                            .font(.title2.weight(.black))
                            .foregroundStyle(MatherTheme.ink)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private var onScreenPictorialView: some View {
        if let p = engine.problem {
            ScrollView {
                VStack(spacing: 20) {
                    FeedbackBannerView(message: engine.feedbackMessage, isCelebrating: engine.showCelebration)
                    roomContextBanner
                    SplitView(
                        target: p.target,
                        leftCount: engine.splitLeftCount,
                        onAdjust: { _ in },     // read-only — split determined by room phase
                        onSubmit: { engine.submitPictorial() },
                        isLocked: true
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    private var onScreenAbstractView: some View {
        if let p = engine.problem {
            ScrollView {
                VStack(spacing: 20) {
                    FeedbackBannerView(message: engine.feedbackMessage, isCelebrating: engine.showCelebration)
                    roomContextBanner
                    EquationResolveView(
                        target: p.target,
                        leftInput: engine.equationLeftInput,
                        rightInput: engine.equationRightInput,
                        onAppend: { digit, side in
                            switch side {
                            case .left:
                                engine.equationLeftInput = appendDigit(to: engine.equationLeftInput, digit: digit)
                            case .right:
                                engine.equationRightInput = appendDigit(to: engine.equationRightInput, digit: digit)
                            }
                        },
                        onClear: { side in
                            switch side {
                            case .left: engine.equationLeftInput = ""
                            case .right: engine.equationRightInput = ""
                            }
                        },
                        onSubmit: { engine.submitAbstract() }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    private var onScreenTransferView: some View {
        if let p = engine.problem {
            ScrollView {
                VStack(spacing: 20) {
                    FeedbackBannerView(message: engine.feedbackMessage, isCelebrating: engine.showCelebration)
                    roomContextBanner
                    TransferCheckView(
                        problem: p,
                        leftCount: engine.transferLeftCount,
                        rightCount: engine.transferRightCount,
                        onAdjust: { delta, side in
                            switch side {
                            case .left:
                                let next = engine.transferLeftCount + delta
                                if next >= 0 && next <= p.target { engine.transferLeftCount = next }
                            case .right:
                                let next = engine.transferRightCount + delta
                                if next >= 0 && next <= p.target { engine.transferRightCount = next }
                            }
                        },
                        onSubmit: { engine.submitTransfer() }
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }
}

private struct RouteQuestNodeView: View {
    @Bindable var engine: RoomQuestEngine
    let nodeIndex: Int
    let onRequestAbandon: (String) -> Void

    private var node: RouteQuestNode? {
        engine.currentRouteNode
    }

    var body: some View {
        if let node {
            switch node.kind {
            case .station:
                SpotPromptView(engine: engine, spotIndex: nodeIndex, onRequestAbandon: onRequestAbandon)
            default:
                routeInstructionView(for: node)
            }
        } else {
            ProgressView()
                .controlSize(.large)
        }
    }

    private func routeInstructionView(for node: RouteQuestNode) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                Color.clear.frame(height: 64)

                Text("Route Quest")
                    .font(.title.weight(.black))
                    .foregroundStyle(MatherTheme.ink)

                Text("Step \(engine.currentRouteNodeNumber) of \(engine.routeNodeCount)")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(MatherTheme.cardSubtitle)

                routeCue(for: node)

                Text(node.prompt)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(MatherTheme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.78)
                    .padding(.horizontal, 12)

                actionPanel(for: node)

                Spacer(minLength: 40)
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
    }

    @ViewBuilder
    private func routeCue(for node: RouteQuestNode) -> some View {
        switch node.kind {
        case .start:
            Image(systemName: "house.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(MatherTheme.accent)
        case .turn(let targetDegrees, _):
            VStack(spacing: 12) {
                Image(systemName: targetDegrees < 0 ? "arrow.turn.up.left" : "arrow.turn.up.right")
                    .font(.system(size: 96, weight: .bold))
                    .foregroundStyle(MatherTheme.accent)
                Text(engine.currentRouteTurnProgressText)
                    .font(.title2.weight(.black))
                    .foregroundStyle(MatherTheme.warm)
            }
        case .step(let count, _):
            HStack(spacing: 10) {
                ForEach(0..<count, id: \.self) { _ in
                    Image(systemName: "shoeprints.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(MatherTheme.accent)
                }
            }
            .frame(minHeight: 96)
        case .returnHome:
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(MatherTheme.accent)
        case .station:
            EmptyView()
        }
    }

    @ViewBuilder
    private func actionPanel(for node: RouteQuestNode) -> some View {
        CardSurface {
            VStack(spacing: 14) {
                switch node.kind {
                case .start:
                    Button {
                        engine.confirmRouteStart()
                    } label: {
                        Label("Start route", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                case .turn:
                    Button {
                        engine.checkRouteTurn()
                    } label: {
                        Label("Check turn", systemImage: "scope")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    Button("Grown-up confirms turn") {
                        engine.confirmRouteTurnWithParentAssist()
                    }
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(MatherTheme.cardSubtitle)

                case .step:
                    Button {
                        engine.confirmRouteSteps()
                    } label: {
                        Label("Careful steps done", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                case .returnHome:
                    Button {
                        engine.confirmRouteReturnHome()
                    } label: {
                        Label("We're back", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                case .station:
                    EmptyView()
                }

                Text(engine.feedbackMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MatherTheme.cardSubtitle)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Helpers

private func appendDigit(to string: String, digit: Int) -> String {
    let candidate = (string + String(digit)).prefix(2)
    let numeric = Int(candidate) ?? 0
    return numeric > 10 ? string : String(candidate)
}

// MARK: - Inline sub-views

/// One-time parent safety acknowledgement — shown before the first Room Quest session.
private struct SafetyAckView: View {
    @Bindable var engine: RoomQuestEngine
    @State private var checkedItems: Set<Int> = []

    private let checklistItems = [
        "Both spot-cards in the same room as this device",
        "Spots are away from stairs, windows, and balconies",
        "Spots are away from the kitchen",
        "A parent stays nearby during the room phase",
        "Nothing in the activity rewards running or jumping"
    ]

    private var allItemsChecked: Bool {
        checkedItems.count == checklistItems.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Before you start")
                        .font(.largeTitle.weight(.black))
                    Text("Read this once before your first Room Quest session. It only appears once.")
                        .font(.subheadline)
                        .foregroundStyle(MatherTheme.cardSubtitle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                CardSurface {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Safety checklist", systemImage: "checklist")
                            .font(.headline.weight(.semibold))
                        ForEach(Array(checklistItems.enumerated()), id: \.offset) { index, item in
                            safetyItem(item, index: index)
                        }
                        Text(allItemsChecked ? "Checklist complete — you can continue." : "Tick every safety condition to continue.")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(allItemsChecked ? MatherTheme.accent : MatherTheme.coral)
                            .accessibilityIdentifier("room-safety-checklist-status")
                    }
                }

                Button("I understand — let's go") {
                    engine.acknowledgedSafety()
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(!allItemsChecked)
                .opacity(allItemsChecked ? 1 : 0.55)
            }
            .padding(24)
        }
    }

    private func safetyItem(_ text: String, index: Int) -> some View {
        Button {
            if checkedItems.contains(index) {
                checkedItems.remove(index)
            } else {
                checkedItems.insert(index)
            }
        } label: {
            Label(text, systemImage: checkedItems.contains(index) ? "checkmark.circle.fill" : "circle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(checkedItems.contains(index) ? MatherTheme.accent : MatherTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("room-safety-check-\(index)")
        .accessibilityValue(checkedItems.contains(index) ? "Checked" : "Not checked")
    }
}

/// Screen shown while child walks back to the iPad after collecting from both spots.
private struct ReturningView: View {
    @Bindable var engine: RoomQuestEngine
    let onRequestAbandon: (String) -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            MatherTheme.background.ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                Text("Bring them back!")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                if let p = engine.problem {
                    HStack(spacing: 16) {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(MatherTheme.accent)
                        VStack(spacing: 4) {
                            Text("\(p.target)")
                                .font(.system(size: 80, weight: .black, design: .rounded))
                                .foregroundStyle(MatherTheme.accent)
                            Text(p.target == 1 ? "token" : "tokens")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(MatherTheme.ink.opacity(0.7))
                        }
                    }
                } else {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(MatherTheme.accent)
                }

                Spacer()

                Button("We're back!") {
                    engine.markReturned()
                }
                .accessibilityIdentifier("room-return-confirm-button")
                .buttonStyle(PrimaryActionButtonStyle())
                .padding(.horizontal, 40)
                .padding(.bottom, 40)
            }

            // Pause always accessible
            HStack(spacing: 12) {
                roomReturningChromeButton(title: "Pause", systemImage: "pause.circle.fill", accessibilityID: "room-pause-button-returning") {
                    engine.pauseSession()
                }

                roomReturningChromeButton(title: "Home", systemImage: "house.circle.fill", accessibilityID: "room-home-button-returning") {
                    onRequestAbandon("parent_home")
                }
            }
            .padding(24)
        }
    }
}

/// Chrome button for light-background Room Quest screens (dark ink, white pill).
/// Used for Safety Ack, Setup, CPA phases, and Paused screen.
private func roomLightChromeButton(title: String, systemImage: String, accessibilityID: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Label(title, systemImage: systemImage)
            .font(.title2.weight(.semibold))
            .foregroundStyle(MatherTheme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minWidth: 80, minHeight: 80)
            .background(.black.opacity(0.06), in: Capsule())
    }
    .accessibilityIdentifier(accessibilityID)
    .accessibilityLabel(title)
    .accessibilityAddTraits(.isButton)
}

/// Hard pause screen — resume or abandon.
private func roomReturningChromeButton(title: String, systemImage: String, accessibilityID: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Label(title, systemImage: systemImage)
            .font(.title2.weight(.semibold))
            .foregroundStyle(MatherTheme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.white.opacity(0.9), in: Capsule())
    }
    .accessibilityIdentifier(accessibilityID)
    .accessibilityLabel(title)
    .accessibilityAddTraits(.isButton)
}

private struct RoomPausedView: View {
    @Bindable var engine: RoomQuestEngine
    let resumingTo: RoomPhase
    let onRequestAbandon: (String) -> Void

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "pause.circle")
                .font(.system(size: 72))
                .foregroundStyle(MatherTheme.accent)

            Text("Paused")
                .font(.system(size: 42, weight: .black, design: .rounded))

            Text(engine.feedbackMessage)
                .font(.headline)
                .foregroundStyle(MatherTheme.cardSubtitle)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            VStack(spacing: 16) {
                Button("Resume") {
                    engine.resumeSession()
                }
                .buttonStyle(PrimaryActionButtonStyle())

                Button("End session & go home") {
                    onRequestAbandon("parent_abort")
                }
                .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.danger.opacity(0.45)))
                .foregroundStyle(MatherTheme.danger)
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 40)
        }
    }
}

/// Session complete screen — shows feedback and routes back to Home.
private struct RoomCompleteView: View {
    @Bindable var engine: RoomQuestEngine
    let vsEngine: VerticalSliceEngine

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "star.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(MatherTheme.accent)

            Text(engine.feedbackMessage)
                .font(.system(size: 36, weight: .black, design: .rounded))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            Button("Done") {
                vsEngine.returnFromGameplay(defaultRoute: .home)
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .padding(.horizontal, 40)
            .padding(.bottom, 40)
        }
    }
}
