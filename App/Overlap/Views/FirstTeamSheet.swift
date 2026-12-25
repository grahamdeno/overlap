import EventKit
import SwiftUI
import UIKit

/// Start a team from a meeting, in one sheet: why Overlap asks for the calendar (only if it hasn't asked yet),
/// pick a meeting and who's on the team, then set time zones. Then straight back to the clock.
/// The team takes the meeting's name when it doesn't have one of its own yet.
struct FirstTeamSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let teamID: UUID
    let onAddByHand: () -> Void
    let onDone: (Team) -> Void

    enum Step: Hashable { case reason, calendarOff, pick, zones([UUID]) }

    @State private var step: Step
    @State private var askedFirst: Bool
    @State private var chosen: MeetingSeries?
    @State private var unchecked: Set<String> = []
    @State private var pickedSuggestions: Set<String> = []

    init(teamID: UUID, onAddByHand: @escaping () -> Void = {}, onDone: @escaping (Team) -> Void = { _ in }) {
        self.teamID = teamID
        self.onAddByHand = onAddByHand
        self.onDone = onDone
        // Pick the first step before the sheet shows, so it never flashes the wrong one.
        let first = FirstTeamSheet.firstStep(EKEventStore.authorizationStatus(for: .event))
        _step = State(initialValue: first)
        _askedFirst = State(initialValue: first == .reason)
    }

    /// Not asked yet, or only write access from an old build (full access can still be asked for): explain first.
    static func firstStep(_ status: EKAuthorizationStatus) -> Step {
        switch status {
        case .fullAccess: return .pick
        case .notDetermined, .writeOnly: return .reason
        default: return .calendarOff
        }
    }

    private var stepCount: Int { askedFirst ? 3 : 2 }
    private var stepIndex: Int {
        switch step {
        case .reason, .calendarOff: return 1
        case .pick: return askedFirst ? 2 : 1
        case .zones: return stepCount
        }
    }

    /// People you meet with most, for when there are no repeating meetings.
    private var suggestions: [InvitePerson] {
        Array(model.inviteCandidates.filter { !model.isHidden($0) }.prefix(20))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progress
                content
            }
            .background(Theme.ground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .pick, chosen != nil {
                        Button("Back") { chosen = nil }
                    } else if case .zones = step {
                        EmptyView()
                    } else {
                        Button("Cancel") { dismiss() }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isZones)
        .onAppear { model.refresh() }
    }

    private var isZones: Bool { if case .zones = step { return true } else { return false } }

    private var title: String {
        switch step {
        case .reason, .calendarOff: return "Your calendar"
        case .pick: return chosen == nil ? "Pick a meeting" : "Who's on the team?"
        case .zones: return "Set time zones"
        }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(1...stepCount, id: \.self) { i in
                Capsule()
                    .fill(i <= stepIndex ? Theme.accent : Theme.line)
                    .frame(width: i == stepIndex ? 22 : 8, height: 8)
            }
            Spacer()
            Text("Step \(stepIndex) of \(stepCount)")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(stepIndex) of \(stepCount)")
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .reason: reason
        case .calendarOff: calendarOff
        case .pick: pick
        case .zones(let ids):
            ZoneSetupList(ids: ids)
                .safeAreaInset(edge: .bottom) {
                    bottomButton("Done") { finish() }
                }
        }
    }

    // MARK: Steps

    private var reason: some View {
        calendarStep(symbol: "calendar", tint: Theme.accent, title: "Read your calendar on this iPhone?",
                     text: "Overlap looks at your meetings to find who is invited, so you can pick your team. Later, it shows which of your meetings your teammates are in. It reads meeting times, titles and invitees on this iPhone only. Nothing is sent anywhere, and Overlap never changes your calendar.",
                     action: "Continue") {
            Task {
                await model.requestCalendar()
                step = model.isCalendarAuthorized ? .pick : .calendarOff
            }
        }
    }

    private var calendarOff: some View {
        calendarStep(symbol: "calendar.badge.exclamationmark", tint: Theme.muted, title: "Calendar access is off",
                     text: "Turn it on in Settings to start from a meeting, or add people yourself.",
                     action: "Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
    }

    /// Words that scroll, with both buttons always on screen below them, at every text size.
    private func calendarStep(symbol: String, tint: Color, title: String, text: String, action: String,
                              onAction: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 34))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                Button(action: onAction) {
                    Text(action).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                wideButton("Add people yourself") { addByHand() }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .background(Theme.ground)
        }
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
    }

    @ViewBuilder
    private var pick: some View {
        if let s = chosen {
            let picked = s.people.filter { !unchecked.contains($0.id) }
            List {
                Section {
                    ForEach(s.people) { p in
                        checkRow(p.label, on: !unchecked.contains(p.id)) {
                            if unchecked.contains(p.id) { unchecked.remove(p.id) } else { unchecked.insert(p.id) }
                        }
                    }
                } header: {
                    Text("\(s.title) · \(picked.count) of \(s.people.count) checked")
                } footer: {
                    Text("Uncheck anyone who isn't on the team.")
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomButton(addLabel(picked.count), disabled: picked.isEmpty) { add(picked, meetingTitle: s.title) }
            }
        } else if model.meetingSeries.isEmpty {
            let picked = suggestions.filter { pickedSuggestions.contains($0.id) }
            List {
                Section {
                    if suggestions.isEmpty {
                        Text("No one found in your recent meetings.").foregroundStyle(Theme.muted)
                    }
                    ForEach(suggestions) { p in
                        checkRow(p.label, sub: p.count >= 2 ? "In \(p.count) of your meetings" : nil,
                                 on: pickedSuggestions.contains(p.id)) {
                            if pickedSuggestions.contains(p.id) { pickedSuggestions.remove(p.id) } else { pickedSuggestions.insert(p.id) }
                        }
                    }
                } header: {
                    Text("No repeating meetings found. Pick people you meet with.")
                        .textCase(nil)
                }
                Section {
                    Button("Add someone new") { addByHand() }
                        .frame(minHeight: 44)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomButton(addLabel(picked.count), disabled: picked.isEmpty) { add(picked, meetingTitle: nil) }
            }
        } else {
            List {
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
                                    .foregroundStyle(Theme.control)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("Your repeating meetings from the last 30 days and the next 30, read on this iPhone.")
                }
                Section {
                    Button("Add someone new") { addByHand() }
                        .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: Pieces

    private func checkRow(_ label: String, sub: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).foregroundStyle(Theme.ink)
                    if let sub { Text(sub).font(.footnote).foregroundStyle(Theme.muted) }
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(on ? Theme.accent : Theme.control)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func bottomButton(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .disabled(disabled)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(Theme.ground)
    }

    private func addLabel(_ n: Int) -> String {
        n == 0 ? "Pick people to add" : "Add \(n) \(n == 1 ? "person" : "people")"
    }

    private func add(_ invites: [InvitePerson], meetingTitle: String?) {
        let ids = model.addPeople(from: invites)
        guard var t = model.teams.first(where: { $0.id == teamID }) else { return }
        for id in ids where !t.memberIDs.contains(id) { t.memberIDs.append(id) }
        if let meetingTitle, FirstTeamSheet.hasPlaceholderName(t) {
            t.name = TeamClock.teamName(fromMeeting: meetingTitle)
        }
        model.saveTeam(t)
        let unplaced = ids.filter { model.person($0)?.isPlaced == false }
        if unplaced.isEmpty { finish() } else { step = .zones(unplaced) }
    }

    /// Names a team gets before anyone names it.
    static func hasPlaceholderName(_ t: Team) -> Bool {
        let n = t.name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty || [TeamMigration.firstTeamName, "New team", "Team"].contains(n)
    }

    private func addByHand() {
        onAddByHand()
        dismiss()
    }

    private func finish() {
        if let t = model.teams.first(where: { $0.id == teamID }) { onDone(t) }
        dismiss()
    }
}
