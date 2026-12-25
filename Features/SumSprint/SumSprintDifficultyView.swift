import SwiftUI

/// Pre-session screen where the child (or parent) picks a difficulty tier.
///
/// Relaxed → Standard → Sprint ramp up time pressure and card count.
/// The selection is passed straight to SumSprintEngine.selectDifficulty(_:)
/// which kicks off the session immediately.
struct SumSprintDifficultyView: View {

    let engine: SumSprintEngine
    let onExit: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                ForEach(SumSprintDifficulty.allCases, id: \.self) { difficultyCard($0) }
            }
            .frame(maxWidth: 620)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(MatherTheme.background.ignoresSafeArea())
    }

    // MARK: - Header

    private var header: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .top))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text("Sum Sprint")
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(MatherTheme.ink)
                Text("Choose your challenge")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MatherTheme.cardSubtitle)
            }
            if !typeSize.isAccessibilitySize { Spacer() }
            Button(action: onExit) { Text("Done").frame(minWidth: 88, minHeight: 80) }
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize()
                .background(
                    MatherTheme.ink.opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
        }
    }

    // MARK: - Difficulty cards

    private func difficultyTitle(_ diff: SumSprintDifficulty) -> some View {
        Text(diff.label).font(.title2.weight(.black)).foregroundStyle(MatherTheme.ink)
    }

    private func difficultyCard(_ diff: SumSprintDifficulty) -> some View {
        Button {
            engine.selectDifficulty(diff)
        } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Text(diff.emoji).font(.system(size: 40))
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack { difficultyTitle(diff); timerBadge(diff) }.fixedSize()
                        VStack(alignment: .leading) { difficultyTitle(diff); timerBadge(diff) }
                    }
                    Text(diff.description)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MatherTheme.cardSubtitle)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.system(size: 26)).foregroundStyle(diff.timerColor)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(diff.timerColor.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(diff.timerColor.opacity(0.3), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(diff.label): \(diff.description)")
    }

    /// Small pill showing seconds-per-card or "No timer".
    private func timerBadge(_ diff: SumSprintDifficulty) -> some View {
        let label: String = {
            if let secs = diff.secondsPerCard {
                return "\(Int(secs))s"
            } else {
                return "∞"
            }
        }()

        return Text(label)
            .font(.caption.weight(.bold))
            .foregroundStyle(diff.timerColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(diff.timerColor.opacity(0.15), in: Capsule())
    }
}
