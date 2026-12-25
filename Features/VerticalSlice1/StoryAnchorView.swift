import SwiftUI

struct StoryAnchorView: View {
    let prompt: NumberStoryPrompt
    let onStartBuilding: () -> Void

    private func part(_ count: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            if count <= 5 {
                ForEach(0..<count, id: \.self) { _ in Circle().fill(color).frame(maxWidth: 17).aspectRatio(1, contentMode: .fit) }
            }
            Text("\(count)").font(.title3.bold())
        }
        .padding(8)
        .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }

    var body: some View {
        VS1Card {
            VStack(alignment: .leading, spacing: 18) {
                Text(prompt.title)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(MatherTheme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 14) {
                    part(prompt.leftPart, color: MatherTheme.warm)
                    Image(systemName: "plus").accessibilityLabel("plus")
                    part(prompt.rightPart, color: MatherTheme.accent)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(prompt.leftPart) and \(prompt.rightPart)")

                Text(prompt.spokenIntro)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(MatherTheme.ink)
                    .lineLimit(4)
                    .minimumScaleFactor(0.78)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("story-anchor-spoken-intro")

                Text(prompt.reminder)
                    .font(.headline.weight(.black))
                    .foregroundStyle(MatherTheme.accent)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 16)
                    .background(
                        Capsule(style: .continuous)
                            .fill(MatherTheme.accent.opacity(0.14))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(MatherTheme.accent.opacity(0.35), lineWidth: 2)
                    )
                    .accessibilityIdentifier("story-anchor-reminder-pill")

                VS1PrimaryButton(title: "Start building", systemImage: "play.fill", action: onStartBuilding)
                    .accessibilityIdentifier("story-anchor-start-button")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("story-anchor-card")
    }
}
