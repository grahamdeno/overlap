import EventKit
import SwiftUI
import UIKit

/// Create or change a team in one list: who's on it (checked, at the top), people you meet with most,
/// then everyone else A to Z. Every tap saves; Done closes. Each person appears once.
struct TeamEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var team: Team
    @State private var search = ""
    @State private var placing: Person?
    @State private var addingByHand = false
    @State private var pickingMeeting = false
    @State private var confirmDelete = false
    @State private var reorderingTeams = false
    @State private var showReason = false
    @State private var zonesFor: [UUID]?
    private let onDone: (Team) -> Void
    private let opensWithMeeting: Bool

    /// `startFromMeeting` opens the meeting picker (asking for the calendar first if needed) as soon as the editor shows.
    init(team: Team, startFromMeeting: Bool = false, onDone: @escaping (Team) -> Void = { _ in }) {
        var t = team
        if t.name.trimmingCharacters(in: .whitespaces).isEmpty { t.name = "New team" }
        _team = State(initialValue: t)
        self.onDone = onDone
        self.opensWithMeeting = startFromMeeting
    }

    private var calendarOff: Bool {
        model.calendarStatus == .denied || model.calendarStatus == .restricted
    }

    /// Start from a meeting: ask for the calendar with one plain reason first, then show the meetings.
    private func beginMeeting() {
        if model.isCalendarAuthorized {
            pickingMeeting = true
        } else if model.calendarStatus == .notDetermined {
            showReason = true
        }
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
                                beginMeeting()
                            } label: {
                                Label(team.memberIDs.isEmpty ? "Start from a meeting" : "Add people from a meeting",
                                      systemImage: "calendar")
                                    .font(team.memberIDs.isEmpty ? .body.weight(.bold) : .body)
                                    .frame(minHeight: 44)
                            }
                            .disabled(model.isCalendarAuthorized && model.meetingSeries.isEmpty)
                        }
                        Button {
                            addingByHand = true
                        } label: {
                            Label("Add someone new", systemImage: "person.badge.plus").frame(minHeight: 44)
                        }
                    } footer: {
                        if model.isCalendarAuthorized && model.meetingSeries.isEmpty {
                            Text("No repeating meetings in the last 30 days or the next 30.")
                        } else if team.memberIDs.isEmpty && !calendarOff {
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
                        Text("Press and hold anyone to edit or hide them. People come from your saved list and your calendar invites, read on this iPhone.")
                    }
                }

            }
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
                if opensWithMeeting && team.memberIDs.isEmpty {
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        beginMeeting()
                    }
                }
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
            .sheet(isPresented: $pickingMeeting) {
                MeetingPicker(teamName: team.name) { invites in
                    let ids = model.addPeople(from: invites)
                    for id in ids where !team.memberIDs.contains(id) {
                        team.memberIDs.append(id)
                    }
                    // Anyone new needs a time zone: show them all on one list.
                    let unplaced = ids.filter { model.person($0)?.isPlaced == false }
                    if !unplaced.isEmpty {
                        Task {
                            try? await Task.sleep(for: .milliseconds(500))
                            zonesFor = unplaced
                        }
                    }
                }
            }
            .sheet(isPresented: $showReason) {
                CalendarReasonSheet {
                    Task {
                        await model.requestCalendar()
                        try? await Task.sleep(for: .milliseconds(400))
                        if model.isCalendarAuthorized { pickingMeeting = true }
                    }
                }
            }
            .sheet(isPresented: Binding(get: { zonesFor != nil }, set: { if !$0 { zonesFor = nil } })) {
                ZoneSetupSheet(ids: zonesFor ?? [])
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
            } else {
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

    private func row(_ e: Entry) -> some View {
        let on = isOn(e)
        let sub = subtitle(e)
        return Button {
            toggle(e)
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
                                .background(MarkStyle.pill, in: Capsule())
                        }
                    }
                    if !sub.isEmpty {
                        Text(sub).font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(on ? Theme.accent : Color(hex: 0xB9C0CC))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(on ? "On \(team.name)" : "Not on \(team.name)")
        .accessibilityHint(on ? "Takes them off this team" : "Adds them to this team")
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
        .accessibilityActions {
            if let p = e.person {
                Button("Edit \(p.shownName)") { placing = p }
            }
            if let invite = e.invite, !on {
                Button("Hide from this list") { model.hide(invite) }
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

/// Pick a repeating meeting; its invitees come in checked. Uncheck anyone who isn't on the team, then add.
struct MeetingPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let teamName: String
    let onAdd: ([InvitePerson]) -> Void
    @State private var chosen: MeetingSeries?
    @State private var unchecked: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                if let s = chosen {
                    Section {
                        ForEach(s.people) { p in
                            let on = !unchecked.contains(p.id)
                            Button {
                                if on { unchecked.insert(p.id) } else { unchecked.remove(p.id) }
                            } label: {
                                HStack {
                                    Text(p.label).foregroundStyle(Theme.ink)
                                    Spacer()
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.title2)
                                        .foregroundStyle(on ? Theme.accent : Color(hex: 0xB9C0CC))
                                        .accessibilityHidden(true)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    } header: {
                        Text("\(s.title) · \(s.people.count - unchecked.count) of \(s.people.count) checked")
                    }
                } else {
                    Section {
                        ForEach(model.meetingSeries) { s in
                            Button {
                                chosen = s
                                unchecked = []
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(s.title).foregroundStyle(Theme.ink)
                                        Text("Next: \(Clock(use24: false).shortDay(s.next)) · \(s.people.count) people")
                                            .font(.footnote)
                                            .foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(Theme.muted)
                                        .accessibilityHidden(true)
                                }
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } footer: {
                        Text("Your repeating meetings from the last 30 days and the next 30.")
                    }
                }
            }
            .navigationTitle(chosen == nil ? "Start from a meeting" : "Who's on \(teamName)?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(chosen == nil ? "Cancel" : "Back") {
                        if chosen == nil { dismiss() } else { chosen = nil }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let s = chosen {
                    let picked = s.people.filter { !unchecked.contains($0.id) }
                    Button {
                        onAdd(picked)
                        dismiss()
                    } label: {
                        Text("Add \(picked.count) \(picked.count == 1 ? "person" : "people") to \(teamName)")
                            .font(.body.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(picked.isEmpty)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
        }
    }
}
