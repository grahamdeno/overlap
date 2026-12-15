import EventKit
import SwiftUI
import UIKit

/// Create or change a team in one list: who's on it (checked, at the top), people you meet with most,
/// then everyone else A to Z. Every tap saves; Done closes. Each person appears once.
struct TeamEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var team: Team
    @State private var search = ""
    @State private var placing: Person?
    @State private var addingByHand = false
    @State private var fromMeeting = false
    @State private var addAfterMeeting = false
    @State private var confirmDelete = false
    @State private var reorderingTeams = false
    /// The last person taken off, with where they were, for Undo.
    @State private var removed: Removal?
    private let onDone: (Team) -> Void

    init(team: Team, onDone: @escaping (Team) -> Void = { _ in }) {
        var t = team
        if t.name.trimmingCharacters(in: .whitespaces).isEmpty { t.name = "New team" }
        _team = State(initialValue: t)
        self.onDone = onDone
    }

    private var calendarOff: Bool {
        model.calendarStatus == .denied || model.calendarStatus == .restricted
    }

    /// One row: a saved person, someone only seen in invites, or both.
    struct Entry: Identifiable {
        let id: String
        let person: Person?
        let invite: InvitePerson?
        let label: String
        let sortName: String
        let count: Int
    }

    struct Removal: Equatable {
        let person: Person
        let index: Int
        let token = UUID()
    }

    private var query: String { search.trimmingCharacters(in: .whitespaces).lowercased() }

    private func matches(_ e: Entry) -> Bool {
        guard !query.isEmpty else { return true }
        if e.label.lowercased().contains(query) { return true }
        if let p = e.person {
            if (p.goesBy ?? "").lowercased().contains(query) { return true }
            if p.emails.contains(where: { $0.lowercased().contains(query) }) { return true }
            if model.teamNames(for: p.id).contains(where: { $0.lowercased().contains(query) }) { return true }
        }
        if let i = e.invite, i.emails.contains(where: { $0.contains(query) }) { return true }
        return false
    }

    /// Everyone: saved people, then invitees not yet saved. Hidden invitees are left out.
    private var everyone: [Entry] {
        var list: [Entry] = []
        var seen = Set<UUID>()
        let invites = model.inviteCandidates
        for p in model.people {
            let invite = invites.first { model.person(for: $0)?.id == p.id }
            list.append(Entry(id: p.id.uuidString, person: p, invite: invite, label: p.fullLabel,
                              sortName: p.name.lowercased(), count: invite?.count ?? 0))
            seen.insert(p.id)
        }
        for i in invites where !model.isHidden(i) {
            if let p = model.person(for: i), seen.contains(p.id) { continue }
            list.append(Entry(id: i.id, person: nil, invite: i, label: i.label,
                              sortName: i.name.lowercased(), count: i.count))
        }
        return list
    }

    private func isOn(_ e: Entry) -> Bool {
        e.person.map { team.memberIDs.contains($0.id) } ?? false
    }

    private func onNoTeam(_ e: Entry) -> Bool {
        e.person.map { model.teamNames(for: $0.id).isEmpty } ?? true
    }

    private var onTeam: [Entry] {
        everyone.filter(isOn).filter(matches).sorted { $0.sortName < $1.sortName }
    }

    /// Up to five people you meet with often who aren't on any team yet.
    private var suggested: [Entry] {
        let top = everyone
            .filter { !isOn($0) && $0.count >= 2 && onNoTeam($0) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.sortName < $1.sortName }
            .prefix(5)
        return Array(top).filter(matches)
    }

    private var everyoneElse: [Entry] {
        let shown = Set(suggested.map(\.id))
        return everyone.filter { !isOn($0) && !shown.contains($0.id) }.filter(matches).sorted { $0.sortName < $1.sortName }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Team name", text: $team.name)
                        .font(.body.weight(.semibold))
                        .textInputAutocapitalization(.words)
                        .frame(minHeight: 44)
                } header: {
                    Text("Team name")
                }

                if query.isEmpty {
                    Section {
                        if calendarOff {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.muted).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Calendar access is off").font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                    Text("You can still add people yourself.").font(.footnote).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Button("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                }
                                .buttonStyle(.borderless)
                            }
                            .frame(minHeight: 44)
                        } else {
                            Button {
                                fromMeeting = true
                            } label: {
                                Label(team.memberIDs.isEmpty ? "Start from a meeting" : "Add people from a meeting",
                                      systemImage: "calendar")
                                    .font(team.memberIDs.isEmpty ? .body.weight(.bold) : .body)
                                    .frame(minHeight: 44)
                            }
                        }
                        Button {
                            addingByHand = true
                        } label: {
                            Label("Add someone new", systemImage: "person.badge.plus").frame(minHeight: 44)
                        }
                    } footer: {
                        if team.memberIDs.isEmpty && !calendarOff {
                            Text("Pick a repeating meeting, like a daily sync, and everyone invited is checked.")
                        }
                    }
                }

                Section {
                    if onTeam.isEmpty {
                        Text(query.isEmpty ? "No one yet. Check people below, or start from a meeting." : "No one on this team matches.")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(onTeam) { e in row(e) }
                } header: {
                    Text("On this team · \(team.memberIDs.count)")
                }

                if !suggested.isEmpty {
                    Section("Suggested") {
                        ForEach(suggested) { e in row(e) }
                    }
                }

                Section {
                    if everyoneElse.isEmpty && !query.isEmpty {
                        Text("No one else matches \u{201C}\(search)\u{201D}.").foregroundStyle(Theme.muted)
                    }
                    ForEach(everyoneElse) { e in row(e) }
                } header: {
                    Text("Everyone else")
                } footer: {
                    if query.isEmpty {
                        Text("Tap a person to edit them, or the circle to add or remove. Press and hold someone from an invite to hide them. People come from your saved list and your calendar invites, read on this iPhone.")
                    }
                }

            }
            .safeAreaInset(edge: .bottom) {
                if let r = removed { undoBar(r) }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: removed)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search name, email or team")
            .navigationTitle("Edit team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.teams.count > 1 {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            Button("Reorder teams", systemImage: "arrow.left.arrow.right") { reorderingTeams = true }
                            Button("Delete team", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        } label: {
                            Image(systemName: "ellipsis.circle").accessibilityLabel("More")
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { finish() }
                }
            }
            .onDisappear {
                if isUntouchedNewTeam { model.deleteTeam(team.id) }
            }
            .onAppear {
                // A new team exists from the start, so every tap can save.
                if !model.teams.contains(where: { $0.id == team.id }) { model.saveTeam(team) }
            }
            .onChange(of: team) { _, new in
                var t = new
                if t.name.trimmingCharacters(in: .whitespaces).isEmpty { t.name = "Team" }
                model.saveTeam(t)
            }
            .sheet(item: $placing) { p in PersonEditor(person: p) }
            .sheet(isPresented: $addingByHand) {
                PersonEditor(person: Person(name: "", city: "", timeZoneID: "")) { saved in
                    if !team.memberIDs.contains(saved.id) { team.memberIDs.append(saved.id) }
                }
            }
            .sheet(isPresented: $fromMeeting, onDismiss: {
                // The meeting sheet saves straight to the team; pick up its changes here.
                if let saved = model.teams.first(where: { $0.id == team.id }) { team = saved }
                if addAfterMeeting {
                    addAfterMeeting = false
                    addingByHand = true
                }
            }) {
                FirstTeamSheet(teamID: team.id, onAddByHand: { addAfterMeeting = true })
            }
            .sheet(isPresented: $reorderingTeams) { TeamOrderSheet() }
            .confirmationDialog("Delete \(team.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete team", role: .destructive) {
                    model.deleteTeam(team.id)
                    dismiss()
                }
            } message: {
                Text("The people stay saved and stay on any other teams.")
            }
        }
    }

    /// A new team left empty and unnamed is removed instead of kept.
    private var isUntouchedNewTeam: Bool {
        team.memberIDs.isEmpty && team.name == "New team" && model.teams.count > 1
    }

    private func finish() {
        if isUntouchedNewTeam {
            model.deleteTeam(team.id)
            dismiss()
            return
        }
        var t = team
        t.name = t.name.trimmingCharacters(in: .whitespaces)
        if t.name.isEmpty { t.name = "Team" }
        model.saveTeam(t)
        onDone(t)
        dismiss()
    }

    private func toggle(_ e: Entry) {
        if let p = e.person {
            if let i = team.memberIDs.firstIndex(of: p.id) {
                team.memberIDs.remove(at: i)
                let r = Removal(person: p, index: i)
                removed = r
                AccessibilityNotification.Announcement("Removed \(p.shownName) from \(team.name). Undo available.").post()
                // With VoiceOver or Switch Control the bar stays until the next removal or Done.
                if !UIAccessibility.isVoiceOverRunning && !UIAccessibility.isSwitchControlRunning {
                    Task {
                        try? await Task.sleep(for: .seconds(6))
                        if removed?.token == r.token { removed = nil }
                    }
                }
            } else {
                if removed?.person.id == p.id { removed = nil }
                team.memberIDs.append(p.id)
            }
        } else if let invite = e.invite {
            for id in model.addPeople(from: [invite]) where !team.memberIDs.contains(id) {
                team.memberIDs.append(id)
            }
        }
    }

    private func subtitle(_ e: Entry) -> String {
        var parts: [String] = []
        if let p = e.person {
            parts.append(p.isPlaced ? p.city : "Needs a city")
            let others = model.teamNames(for: p.id).filter { $0 != team.name }
            if !others.isEmpty { parts.append("Also on " + others.joined(separator: ", ")) }
        }
        if !isOn(e) {
            if e.count >= 2 {
                parts.append("In \(e.count) of your meetings")
            } else if onNoTeam(e) {
                parts.append("Not on a team yet")
            }
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Takes back the last removal, putting the person where they were.
    private func undo(_ r: Removal) {
        if !team.memberIDs.contains(r.person.id) {
            team.memberIDs.insert(r.person.id, at: min(r.index, team.memberIDs.count))
        }
        removed = nil
        AccessibilityNotification.Announcement("\(r.person.shownName) is back on \(team.name)").post()
    }

    private func undoBar(_ r: Removal) -> some View {
        HStack(spacing: 12) {
            Text("Removed \(r.person.shownName) from \(team.name)")
                .font(.subheadline)
                .foregroundStyle(Color(uiColor: .systemBackground))
                .lineLimit(2)
            Spacer(minLength: 8)
            Button { undo(r) } label: {
                Text("Undo")
                    .font(.subheadline.weight(.bold))
                    .underline()
                    .foregroundStyle(Color(uiColor: .systemBackground))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .background(Color(uiColor: .label), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    /// The row opens the person to edit (someone only seen in invites is added instead).
    /// The circle on the right is the only thing that adds or removes.
    private func row(_ e: Entry) -> some View {
        let on = isOn(e)
        let sub = subtitle(e)
        return HStack(spacing: 8) {
            Button {
                if let p = e.person { placing = p } else { toggle(e) }
            } label: {
                HStack(spacing: 12) {
                    if let p = e.person {
                        Avatar(person: p, size: 36)
                    } else {
                        Initials(text: Self.initials(e.label), size: 36)
                            .clipShape(Circle())
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(e.label)
                                .font(.body.weight(on ? .semibold : .regular))
                                .foregroundStyle(Theme.ink)
                            if let nick = e.person?.goesBy, !nick.isEmpty {
                                Text(nick)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.muted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 1)
                                    .background(Theme.chip, in: Capsule())
                            }
                        }
                        if !sub.isEmpty {
                            Text(sub).font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHint(e.person == nil ? "Adds them to this team" : "Opens to edit")
            .accessibilityValue(on ? "On \(team.name)" : "Not on \(team.name)")
            .accessibilityActions {
                if let invite = e.invite, !on {
                    Button("Hide from this list") { model.hide(invite) }
                }
            }

            Button {
                toggle(e)
            } label: {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(on ? Theme.accent : Theme.control)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(on ? "Remove \(e.label) from \(team.name)" : "Add \(e.label) to \(team.name)")
        }
        .contextMenu {
            if let p = e.person {
                Button("Edit \(p.shownName)", systemImage: "pencil") { placing = p }
            }
            if let invite = e.invite, !on {
                Button("Hide from this list", systemImage: "eye.slash") { model.hide(invite) }
            }
        }
        .swipeActions {
            if let invite = e.invite, !on {
                Button("Hide") { model.hide(invite) }.tint(Theme.muted)
            }
        }
    }

    /// "MAJ George Kilgore, US Army" -> "GK".
    static func initials(_ label: String) -> String {
        let beforeComma = label.split(separator: ",").first.map(String.init) ?? label
        let words = beforeComma.split(separator: " ").map(String.init).filter { !DirectoryName.ranks.contains($0) }
        let first = words.first?.first.map(String.init) ?? ""
        let last = words.count > 1 ? (words.last?.first.map(String.init) ?? "") : ""
        return (first + last).uppercased()
    }
}
