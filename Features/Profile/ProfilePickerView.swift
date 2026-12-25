import SwiftUI

struct ProfilePickerView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Bindable var store: KidProfileStore
    let onPicked: () -> Void

    @State private var showingAddForm = false
    @State private var newName = ""
    @State private var newEmoji = KidProfileStore.emojiChoices[0]

    private var columns: [GridItem] {
        ResponsiveLayout.profileColumns(for: horizontalSizeClass)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                MatherTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Text("Who's playing?")
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .foregroundStyle(MatherTheme.ink)
                            .padding(.top, 8)

                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(store.profiles, id: \.id) { profile in
                                profileTile(profile)
                            }
                            addTile
                        }

                        if showingAddForm {
                            addForm
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: ResponsiveLayout.profilePickerMaxWidth(for: horizontalSizeClass), alignment: .leading)
                    .padding(ResponsiveLayout.contentPadding(for: horizontalSizeClass))
                    .frame(maxWidth: .infinity)
                    .animation(.spring(duration: 0.3), value: showingAddForm)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func profileTile(_ profile: StoredKidProfile) -> some View {
        let isActive = store.activeProfileId == profile.id
        let showsTruncationFeedback = profile.name.count > 14

        return Button {
            store.setActiveProfile(id: profile.id)
            onPicked()
        } label: {
            VStack(spacing: 8) {
                Text(profile.emoji)
                    .font(.system(size: 52))
                    .frame(width: 80, height: 80)
                    .background(MatherTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                Text(profile.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(MatherTheme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.82)

                if showsTruncationFeedback {
                    Text("Name shortened")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(MatherTheme.cardSubtitle)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                isActive
                    ? MatherTheme.accent.opacity(0.12)
                    : MatherTheme.card.opacity(0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        isActive ? MatherTheme.accent : Color.clear,
                        lineWidth: 2
                    )
            )
            .overlay(alignment: .topTrailing) {
                if isActive {
                    Label("Active", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(MatherTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(MatherTheme.card.opacity(0.94), in: Capsule())
                        .padding(8)
                        .accessibilityIdentifier("profile-active-badge")
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(profile.name), \(profile.emoji)\(isActive ? ", active profile" : "")")
        .accessibilityHint(showsTruncationFeedback ? "Name is shortened visually; full name is \(profile.name)." : "")
    }

    private var addTile: some View {
        Button {
            let used = Set(store.profiles.map(\.emoji))
            newEmoji = KidProfileStore.emojiChoices.first { !used.contains($0) } ?? KidProfileStore.emojiChoices[0]
            withAnimation { showingAddForm = true }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(MatherTheme.accent)
                    .frame(width: 80, height: 80)
                    .background(MatherTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                Text("Add Kid")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(MatherTheme.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(MatherTheme.card.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New profile")
                .font(.title3.weight(.black))
                .foregroundStyle(MatherTheme.ink)

            TextField("Name", text: $newName)
                .font(.title3.weight(.semibold))
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .onChange(of: newName) { _, v in
                    if v.count > 20 { newName = String(v.prefix(20)) }
                }

            Text("Pick an emoji")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: ResponsiveLayout.profileEmojiPickerColumns(), spacing: 12) {
                ForEach(KidProfileStore.emojiChoices, id: \.self) { emoji in
                    Button {
                        newEmoji = emoji
                    } label: {
                        Text(emoji)
                            .font(.system(size: 32))
                            .frame(
                                width: ResponsiveLayout.profileEmojiPickerMinimumTouchTarget,
                                height: ResponsiveLayout.profileEmojiPickerMinimumTouchTarget
                            )
                            .background(newEmoji == emoji ? MatherTheme.accent.opacity(0.2) : MatherTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(newEmoji == emoji ? MatherTheme.accent : Color.clear, lineWidth: 2)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Group {
                if ResponsiveLayout.isWide(horizontalSizeClass) {
                    HStack(spacing: 12) {
                        actionButtons
                    }
                } else {
                    VStack(spacing: 12) {
                        actionButtons
                    }
                }
            }
        }
        .padding(20)
        .background(MatherTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var actionButtons: some View {
        Group {
            Button("Cancel") {
                newName = ""
                newEmoji = KidProfileStore.emojiChoices[0]
                withAnimation { showingAddForm = false }
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.card))

            Button("Save & Play") {
                guard !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                store.addProfile(name: newName, emoji: newEmoji)
                onPicked()
            }
            .buttonStyle(SecondaryTileButtonStyle(fill: MatherTheme.accent.opacity(0.85)))
            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
