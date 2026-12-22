import EventKit
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60
    @AppStorage(SettingsKey.myName) private var myName = ""
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system.rawValue
    @AppStorage(SettingsKey.rulerHand) private var rulerHand = RulerHand.right.rawValue
    @Environment(AppModel.self) private var model
    @State private var showPro = false

    var body: some View {
        NavigationStack {
            Form {
                // 1. Your day: drives every status word and the shared hours, so it comes first.
                Section {
                    DatePicker("Start", selection: binding($myStart), displayedComponents: .hourAndMinute)
                    DatePicker("End", selection: binding($myEnd), displayedComponents: .hourAndMinute)
                } header: {
                    Text(Self.sectionTitles[0])
                } footer: {
                    Text("Sets your status and the shared hours.")
                }
                // 2. Display: how the screen looks.
                Section(Self.sectionTitles[1]) {
                    Toggle("24-hour time", isOn: $use24)
                        .frame(minHeight: 44)
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Text(option.label).tag(option.rawValue)
                        }
                    }
                    .frame(minHeight: 44)
                    Picker("Thumb on the ruler", selection: $rulerHand) {
                        ForEach(RulerHand.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .frame(minHeight: 44)
                }
                // 3. Copying times: both settings only change the copied text.
                Section {
                    TextField("Your name", text: $myName)
                        .textInputAutocapitalization(.words)
                        .frame(minHeight: 44)
                    Toggle("Add UTC (Zulu)", isOn: $zulu)
                        .frame(minHeight: 44)
                } header: {
                    Text(Self.sectionTitles[2])
                } footer: {
                    Text("Your name replaces \u{201C}you\u{201D} in copied times.")
                }
                // 4. Overlap Pro.
                Section {
                    if model.isPro {
                        Label("Overlap Pro is on", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.accentDeep)
                            .frame(minHeight: 44)
                    } else {
                        Button {
                            showPro = true
                        } label: {
                            HStack {
                                Text("Overlap Pro")
                                Spacer()
                                Text(model.store.price ?? "").foregroundStyle(Theme.muted)
                            }
                            .frame(minHeight: 44)
                        }
                        Button("Restore purchase") { Task { await model.store.restore() } }
                            .frame(minHeight: 44)
                    }
                } header: {
                    Text(Self.sectionTitles[3])
                } footer: {
                    Text(model.store.message ?? (model.isPro ? "More teams, widgets and pictures." : "More teams, widgets and pictures, for one purchase."))
                }
                // 5. Calendar: access, and people hidden from the invite list.
                Section {
                    HStack {
                        Text("Calendar access")
                        Spacer()
                        Text(model.isCalendarAuthorized ? "On" : (model.calendarStatus == .notDetermined ? "Not asked yet" : "Off"))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 44)
                    if model.calendarStatus == .notDetermined {
                        Button("Allow calendar access") { Task { await model.requestCalendar() } }
                            .frame(minHeight: 44)
                    } else if !model.isCalendarAuthorized {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .frame(minHeight: 44)
                    }
                    if !model.hiddenInvites.isEmpty {
                        NavigationLink {
                            HiddenPeopleView()
                        } label: {
                            LabeledContent("Hidden from invites", value: "\(model.hiddenInvites.count)")
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("hiddenInvitesRow")
                    }
                } header: {
                    Text(Self.sectionTitles[4])
                } footer: {
                    Text("Used to find your team and show your meetings with them. Read on this iPhone only, never changed.")
                }
                // 6. Privacy and support.
                Section {
                    Text("Overlap keeps your people and settings on this iPhone. It reads your calendar here, and it never sends anything anywhere.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    Link(destination: AppLinks.privacy) {
                        Label("Privacy policy", systemImage: "hand.raised").frame(minHeight: 44)
                    }
                    Link(destination: AppLinks.support) {
                        Label("Support", systemImage: "questionmark.circle").frame(minHeight: 44)
                    }
                    LabeledContent("Version", value: version)
                } header: {
                    Text(Self.sectionTitles[5])
                }
            }
            .sheet(isPresented: $showPro) { ProSheet() }
            .onDisappear { model.store.message = nil }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    /// The settings sections, top to bottom. Tests check this order.
    static let sectionTitles = ["Your day", "Display", "Copying times", "Overlap Pro", "Calendar", "Privacy and support"]

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    private func binding(_ value: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(value.wrappedValue * 60)) },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                value.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}


/// People hidden from the invite list while picking team members, with a way to show each again.
struct HiddenPeopleView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.hiddenInvites) { a in
                    HStack {
                        Text(a.label)
                        Spacer()
                        Button("Show") { model.unhide(a) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text(verbatim: "Show \(a.label)"))
                    }
                    .frame(minHeight: 44)
                }
            } footer: {
                Text("People you hid from the list of invitees when picking team members.")
            }
        }
        .navigationTitle("Hidden from invites")
        .navigationBarTitleDisplayMode(.inline)
    }
}
