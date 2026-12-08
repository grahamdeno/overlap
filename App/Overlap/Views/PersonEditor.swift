import SwiftUI

struct PersonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var person: Person
    @State private var cityQuery: String
    @State private var emailsText: String

    init(person: Person) {
        _person = State(initialValue: person)
        _cityQuery = State(initialValue: person.city)
        _emailsText = State(initialValue: person.emails.joined(separator: ", "))
    }

    private var isNew: Bool { !model.people.contains { $0.id == person.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Name", text: $person.name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    TextField("City or zone, like Stuttgart or CET", text: $cityQuery)
                        .autocorrectionDisabled()
                    let matches = Cities.search(cityQuery)
                    if !(matches.count == 1 && matches[0].name == person.city) {
                        ForEach(matches) { c in
                            Button {
                                person.city = c.name
                                person.timeZoneID = c.timeZoneID
                                cityQuery = c.name
                            } label: {
                                HStack {
                                    Text(c.name).foregroundStyle(Theme.ink)
                                    Spacer()
                                    Text(TimeMath.offsetLabel(TimeMath.offsetMinutes(of: c.timeZone, from: .current, at: .now)))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.muted)
                                    if c.name == person.city && c.timeZoneID == person.timeZoneID {
                                        Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                } header: {
                    Text("Where they work")
                } footer: {
                    Text("\(person.city): \(TimeMath.offsetWords(TimeMath.offsetMinutes(of: person.timeZone, from: .current, at: .now))) of you.")
                }
                Section("Working hours, their time") {
                    DatePicker("Starts", selection: minutesBinding(\.workStart), displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: minutesBinding(\.workEnd), displayedComponents: .hourAndMinute)
                }
                Section {
                    TextField("name@example.com", text: $emailsText)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Email")
                } footer: {
                    Text("Overlap matches this to meeting invites. Separate several with commas.")
                }
                if !isNew {
                    Section {
                        Button("Delete \(person.firstName)", role: .destructive) {
                            model.delete(person.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Place person" : "Edit person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        person.name = person.name.trimmingCharacters(in: .whitespaces)
                        person.emails = emailsText
                            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" })
                            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                            .filter { $0.contains("@") }
                        model.save(person)
                        dismiss()
                    }
                    .disabled(person.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func minutesBinding(_ key: WritableKeyPath<Person, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(person[keyPath: key] * 60)) },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                person[keyPath: key] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}
