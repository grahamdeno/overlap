import SwiftUI

/// Overlap Pro: one purchase for more teams, widgets and pictures. Shown when you reach for one of them.
struct ProSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// What the person tried to do, in a few words: "Add another team".
    var reason: String? = nil

    var body: some View {
        let store = model.store
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .frame(minHeight: 44)
            }
            Text("Overlap Pro")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Theme.ink)
            if let reason {
                Text("\(reason) with Overlap Pro.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)
            }
            VStack(alignment: .leading, spacing: 14) {
                feature("person.3", "More teams", "Keep a clock for every team you work with.")
                feature("rectangle.3.group", "Widgets", "Your team's times on your Home Screen and Lock Screen.")
                feature("person.crop.circle", "Pictures", "Add a picture for each person.")
            }
            .padding(.vertical, 6)
            Spacer(minLength: 8)
            if store.isPro {
                Label("Overlap Pro is on. Thank you.", systemImage: "checkmark.seal.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accentDeep)
                    .frame(maxWidth: .infinity, minHeight: 50)
            } else {
                Button {
                    Task { await store.buy() }
                } label: {
                    Text(store.price.map { "Unlock for \($0)" } ?? "Unlock Overlap Pro")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.busy)
                Text("One purchase, yours to keep. Shared with your family through Family Sharing. No subscription.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                Button("Restore purchase") { Task { await store.restore() } }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(store.busy)
            }
            if let message = store.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .background(Theme.ground)
        .onChange(of: store.isPro) { _, on in if on { dismiss() } }
        .onDisappear { store.message = nil }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
