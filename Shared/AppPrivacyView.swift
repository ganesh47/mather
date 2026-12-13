import SwiftUI

struct AppPrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Label("Learning stays close to home", systemImage: "hand.raised.fill")
                        .font(.title2.weight(.bold))
                    ForEach(AppPrivacy.sections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.title)
                                .font(.headline)
                            Text(section.detail)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        #if os(tvOS)
                        .focusable()
                        #endif
                    }
                    NavigationLink("Bundled artwork credits") { ArtworkCreditsView() }
                        .frame(minHeight: 80)
                        .accessibilityIdentifier("privacy-artwork-credits")
                    Text("Full policy: \(AppPrivacy.policyURL.absoluteString)")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Support: \(AppPrivacy.supportURL.absoluteString)")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Updated \(AppPrivacy.updatedDate)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(AppPrivacy.versionDescription())
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("app-version")
                    Button("Done") { dismiss() }
                        .font(.headline)
                        .frame(minWidth: 100, minHeight: 80)
                        .accessibilityIdentifier("privacy-done")
                }
                .padding(24)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Privacy & About")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            #endif
        }
        .accessibilityIdentifier("privacy-about")
        #if os(tvOS)
        .onExitCommand { dismiss() }
        #endif
    }
}

private struct ArtworkCreditsView: View {
    var body: some View {
        List(AppPrivacy.artworkCredits) { credit in
            VStack(alignment: .leading, spacing: 8) {
                Text(credit.assetName).font(.headline)
                Text(credit.creditLine)
                Text(credit.license).foregroundStyle(.secondary)
                if !credit.sourceUrl.isEmpty {
                    Text(credit.sourceUrl)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("Artwork credits")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
