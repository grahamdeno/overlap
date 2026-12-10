import SwiftUI

/// Create or change a team: its name, who is on it, and people picked from calendar invites.
struct TeamEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var team: Team
    /// Invitees picked to add, by InviteList.key.
    @State private var picked: Set<String> = []
    @State private var placing: Person?
    @State private var addingByHand = false
    @State private var confirmDelete = false
    private let onDone: (Team) -> Void

    init(team: Team, onDone: @escaping (Team) -> Void = { _ in }) {
        _team = State(initialValue: team)
        self.onDone = onDone
    }

    private var isNew: Bool { !model.teams.contains { $0.id == team.id } }

    private var members: [Person] {
        team.memberIDs.compactMap { model.person($0) }
    }

    /// Invitees who aren't on this team yet (saved or not).
    private var candidates: [Attendee] {
        model.inviteCandidates.filter { a in
            guard let p = model.person(for: a) else { return true }
            return !team.memberIDs.contains(p.id)
        }
    }

    /// Saved people not on this team and not already listed from invites.
    private var savedNotOnTeam: [Person] {
        let listed = Set(candidates.compactMap { model.person(for: $0)?.id })
        return model.people
            .filter { !team.memberIDs.contains($0.id) && !listed.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var trimmedName: String { team.name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Team name") {
                    TextField("Team name, like Platform", text: $team.name)
                        .textInputAutocapitalization(.words)
                }

                Section {
                    if members.isEmpty {
                        Text("No one yet. Pick people from your invites below, or add someone by hand.")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(members) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                Text(p.isPlaced ? p.city : "Needs a city")
                                    .font(.subheadline)
                                    .foregroundStyle(p.isPlaced ? Theme.muted : Theme.flag)
                            }
                            Spacer()
                            if !p.isPlaced {
                                Button("Place") { placing = p }
                                    .buttonStyle(.borderless)
                            }
                        }
                        .frame(minHeight: 44)
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                team.memberIDs.removeAll { $0 == p.id }
                            }
                        }
                        .accessibilityAction(named: "Remove from team") {
                            team.memberIDs.removeAll { $0 == p.id }
                        }
                    }
                } header: {
                    Text("On this team")
                }

                Section {
                    if !model.isCalendarAuthorized {
                        Button("Allow calendar access") {
                            Task { await model.requestCalendar() }
                        }
                        .frame(minHeight: 44)
                    } else if candidates.isEmpty {
                        Text("No one new in your invites from the last 30 days or the next 30.")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(candidates) { a in
                        let key = InviteList.key(a)
                        let on = picked.contains(key)
                        Button {
                            if on { picked.remove(key) } else { picked.insert(key) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(on ? Theme.accent : Theme.muted)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(a.name).foregroundStyle(Theme.ink)
                                    if let email = a.email {
                                        Text(email).font(.footnote).foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                } header: {
                    Text("From your invites")
                } footer: {
                    Text("Overlap reads names and emails from your calendar on this iPhone. New people need a city before they show on the clock.")
                }

                if !savedNotOnTeam.isEmpty {
                    Section("Saved people") {
                        ForEach(savedNotOnTeam) { p in
                            Button {
                                team.memberIDs.append(p.id)
                            } label: {
                                Label(p.name, systemImage: "plus.circle")
                                    .foregroundStyle(Theme.ink)
                                    .frame(minHeight: 44)
                            }
                        }
                    }
                }

                Section {
                    Button("Add someone by hand") { addingByHand = true }
                        .frame(minHeight: 44)
                }

                if !isNew && model.teams.count > 1 {
                    Section {
                        Button("Delete team", role: .destructive) { confirmDelete = true }
                            .frame(minHeight: 44)
                    }
                }
            }
            .navigationTitle(isNew ? "New team" : "Edit team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(item: $placing) { p in
                PersonEditor(person: p)
            }
            .sheet(isPresented: $addingByHand) {
                PersonEditor(person: Person(name: "", city: "", timeZoneID: "")) { saved in
                    if !team.memberIDs.contains(saved.id) { team.memberIDs.append(saved.id) }
                }
            }
            .confirmationDialog("Delete \(trimmedName.isEmpty ? "this team" : trimmedName)?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete team", role: .destructive) {
                    model.deleteTeam(team.id)
                    dismiss()
                }
            } message: {
                Text("The people stay saved and stay on any other teams.")
            }
        }
    }

    private func save() {
        let chosen = model.inviteCandidates.filter { picked.contains(InviteList.key($0)) }
        for id in model.addPeople(from: chosen) where !team.memberIDs.contains(id) {
            team.memberIDs.append(id)
        }
        team.name = trimmedName
        model.saveTeam(team)
        onDone(team)
        dismiss()
    }
}
