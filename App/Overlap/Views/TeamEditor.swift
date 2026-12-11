import SwiftUI

/// Create or change a team: its name, who is on it, and people picked from calendar invites.
struct TeamEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var team: Team
    /// Invitees picked to add, by InvitePerson.id.
    @State private var picked: Set<String> = []
    @State private var search = ""
    @State private var placing: Person?
    @State private var addingByHand = false
    @State private var confirmDelete = false
    @State private var reorderingTeams = false
    private let onDone: (Team) -> Void

    init(team: Team, onDone: @escaping (Team) -> Void = { _ in }) {
        _team = State(initialValue: team)
        self.onDone = onDone
    }

    private var isNew: Bool { !model.teams.contains { $0.id == team.id } }

    private var members: [Person] {
        team.memberIDs.compactMap { model.person($0) }
    }

    /// Invitees who aren't on this team yet (saved or not), before search.
    private var allCandidates: [InvitePerson] {
        model.inviteCandidates.filter { a in
            if model.isHidden(a) { return false }
            guard let p = model.person(for: a) else { return true }
            return !team.memberIDs.contains(p.id)
        }
    }

    private var candidates: [InvitePerson] {
        InviteList.filter(allCandidates, search)
    }

    /// Saved people not on this team and not already listed from invites, matching the search.
    private var savedNotOnTeam: [Person] {
        let listed = Set(allCandidates.compactMap { model.person(for: $0)?.id })
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return model.people
            .filter { !team.memberIDs.contains($0.id) && !listed.contains($0.id) }
            .filter { q.isEmpty || $0.name.lowercased().contains(q) || ($0.goesBy ?? "").lowercased().contains(q)
                || $0.emails.contains { $0.contains(q) } }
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
                        // Tap anyone to change their city, hours, nickname or picture.
                        Button {
                            placing = p
                        } label: {
                            HStack {
                                Avatar(person: p, size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.goesBy.map { "\($0) (\(p.fullLabel))" } ?? p.fullLabel)
                                        .font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                    Text(p.isPlaced ? p.city : "Needs a city")
                                        .font(.subheadline)
                                        .foregroundStyle(p.isPlaced ? Theme.muted : Theme.flag)
                                }
                                Spacer()
                                Text(p.isPlaced ? "Edit" : "Place")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.accentDeep)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens their city, hours, nickname and picture")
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
                } footer: {
                    if !members.isEmpty { Text("Tap someone to change where they are. Swipe left to remove them from this team.") }
                }

                Section {
                    if !model.isCalendarAuthorized {
                        Button("Allow calendar access") {
                            Task { await model.requestCalendar() }
                        }
                        .frame(minHeight: 44)
                    } else if allCandidates.isEmpty {
                        Text("No one new in your invites from the last 30 days or the next 30.")
                            .foregroundStyle(Theme.muted)
                    } else if candidates.isEmpty {
                        Text("No one in your invites matches \u{201C}\(search)\u{201D}.")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(candidates) { a in
                        let key = a.id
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
                                    Text(a.label).foregroundStyle(Theme.ink)
                                    let onTeams = model.person(for: a).map { model.teamNames(for: $0.id) } ?? []
                                    if !onTeams.isEmpty {
                                        Text("On " + onTeams.joined(separator: ", "))
                                            .font(.footnote)
                                            .foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .swipeActions {
                            Button("Hide") {
                                picked.remove(key)
                                model.hide(a)
                            }
                            .tint(Theme.muted)
                        }
                        .accessibilityAction(named: "Hide from this list") {
                            picked.remove(key)
                            model.hide(a)
                        }
                    }
                } header: {
                    Text("From your invites")
                } footer: {
                    Text("Swipe left to hide someone you won't add; Settings lists hidden people. Overlap reads names and emails from your calendar on this iPhone. New people need a city before they show on the clock.")
                }

                if !savedNotOnTeam.isEmpty {
                    Section("Saved people") {
                        ForEach(savedNotOnTeam) { p in
                            Button {
                                team.memberIDs.append(p.id)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus.circle").foregroundStyle(Theme.accent).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.fullLabel).foregroundStyle(Theme.ink)
                                        let onTeams = model.teamNames(for: p.id)
                                        if !onTeams.isEmpty {
                                            Text("On " + onTeams.joined(separator: ", "))
                                                .font(.footnote)
                                                .foregroundStyle(Theme.muted)
                                        }
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }

                Section {
                    Button("Add someone by hand") { addingByHand = true }
                        .frame(minHeight: 44)
                }

                if model.teams.count > 1 {
                    Section {
                        Button("Reorder teams") { reorderingTeams = true }
                            .frame(minHeight: 44)
                    } footer: {
                        Text("You can also press and hold a team button to move it left or right.")
                    }
                }

                if !isNew && model.teams.count > 1 {
                    Section {
                        Button("Delete team", role: .destructive) { confirmDelete = true }
                            .frame(minHeight: 44)
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search people")
            .navigationTitle(isNew ? "New team" : "Edit team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $reorderingTeams) { TeamOrderSheet() }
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
        let chosen = model.inviteCandidates.filter { picked.contains($0.id) }
        for id in model.addPeople(from: chosen) where !team.memberIDs.contains(id) {
            team.memberIDs.append(id)
        }
        team.name = trimmedName
        model.saveTeam(team)
        onDone(team)
        dismiss()
    }
}
