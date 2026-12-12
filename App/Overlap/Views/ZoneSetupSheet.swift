import SwiftUI

/// Everyone who needs a time zone, on one list, with one-tap Eastern, Central, Mountain and Pacific.
/// A guess from their own invites is filled in where there is one. Other opens the city search.
struct ZoneSetupSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ids: [UUID]
    @State private var guessed: Set<UUID> = []
    @State private var other: Person?

    private var people: [Person] { ids.compactMap { model.person($0) } }

    /// The zone most people here are in, for "Set all to …".
    private var common: QuickZone? {
        let zones = people.compactMap { QuickZone.matching($0.isPlaced ? $0.timeZoneID : nil) }
        let counts = Dictionary(grouping: zones, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key ?? .central
    }

    var body: some View {
        NavigationStack {
            List {
                if people.count > 1, let common {
                    Section {
                        Button("Set all to \(common.label)") {
                            for p in people { model.save(common.apply(to: p)) }
                            guessed.removeAll()
                        }
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                    }
                }
                Section {
                    ForEach(people) { p in
                        let current = QuickZone.matching(p.isPlaced ? p.timeZoneID : nil)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Avatar(person: p, size: 30)
                                Text(p.fullLabel).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                if guessed.contains(p.id) {
                                    Text("Guessed from their invites").font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                            FlowLayout(spacing: 6) {
                                ForEach(QuickZone.allCases) { z in
                                    chip(z.label, on: current == z) {
                                        model.save(z.apply(to: p))
                                        guessed.remove(p.id)
                                    }
                                }
                                chip(p.isPlaced && current == nil ? p.city : "Other", on: p.isPlaced && current == nil) {
                                    other = p
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .contain)
                    }
                } footer: {
                    Text(people.allSatisfy(\.isPlaced)
                         ? "Everyone has a time zone. You can change any of them later by tapping their row on the clock."
                         : "Pick where each person works. Other opens the city search.")
                }
            }
            .navigationTitle("Set time zones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear(perform: fillGuesses)
            .sheet(item: $other) { p in PersonEditor(person: p) }
        }
    }

    /// Fill in a zone from each person's own invites when it clearly matches one of the four.
    private func fillGuesses() {
        for p in people where !p.isPlaced {
            if let tz = model.zoneHint(email: p.emails.first, name: p.name), let z = QuickZone.matching(tz) {
                model.save(z.apply(to: p))
                guessed.insert(p.id)
            }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? Theme.onAccent : Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(on ? Theme.accent : Theme.chip, in: Capsule())
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One plain reason before Apple's calendar prompt.
struct CalendarReasonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "calendar")
                .font(.system(size: 34))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("Read your calendar on this iPhone?")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text("Overlap looks at who is invited to your meetings so you can pick your team. It reads names and emails only. Nothing is sent anywhere, and Overlap never changes your calendar.")
                .font(.body)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                dismiss()
                onContinue()
            } label: {
                Text("Continue").font(.body.weight(.bold)).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            Button("Not now") { dismiss() }
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
