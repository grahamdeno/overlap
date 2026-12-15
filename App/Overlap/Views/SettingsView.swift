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
    @State private var reorderingTeams = false
    @State private var showPro = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $myName)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Your name")
                } footer: {
                    Text("Used in place of \u{201C}you\u{201D} when you copy times to send to someone.")
                }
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
                    Text("Overlap Pro")
                } footer: {
                    Text(model.store.message ?? (model.isPro ? "More teams, widgets and pictures." : "More teams, widgets and pictures, for one purchase."))
                }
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
                } header: {
                    Text("Calendar")
                } footer: {
                    Text("Used to suggest people from your meetings. Read on this iPhone only; never changed, never sent anywhere.")
                }
                if model.teams.count > 1 {
                    Section("Teams") {
                        Button("Reorder teams") { reorderingTeams = true }
                            .frame(minHeight: 44)
                    }
                }
                if !model.hiddenInvites.isEmpty {
                    Section {
                        ForEach(model.hiddenInvites) { a in
                            HStack {
                                Text(a.label)
                                Spacer()
                                Button("Show") { model.unhide(a) }
                                    .buttonStyle(.borderless)
                            }
                            .frame(minHeight: 44)
                        }
                    } header: {
                        Text("Hidden people")
                    } footer: {
                        Text("People you hid from the list of invitees when picking team members.")
                    }
                }
                Section("Clock") {
                    Toggle("24-hour time", isOn: $use24)
                    Toggle("Add UTC (Zulu) to copied times", isOn: $zulu)
                }
                Section {
                    Picker("Thumb on the ruler", selection: $rulerHand) {
                        ForEach(RulerHand.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                } header: {
                    Text("Ruler")
                } footer: {
                    Text("The needle sits on the other side, so your thumb doesn't cover it.")
                }
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Label(option.label, systemImage: option.symbol).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("Your working hours") {
                    DatePicker("Start", selection: binding($myStart), displayedComponents: .hourAndMinute)
                    DatePicker("End", selection: binding($myEnd), displayedComponents: .hourAndMinute)
                }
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
                } header: {
                    Text("Privacy and support")
                }
                Section {
                    LabeledContent("Version", value: version)
                }
            }
            .sheet(isPresented: $reorderingTeams) { TeamOrderSheet() }
            .sheet(isPresented: $showPro) { ProSheet() }
            .onDisappear { model.store.message = nil }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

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
