import PhotosUI
import SwiftUI

struct PersonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var person: Person
    @State private var cityQuery: String
    /// The city Overlap filled in from this person's own invites. It still needs a tap to be used.
    @State private var guessedCity: String?
    @State private var emailsText: String
    @State private var photoItem: PhotosPickerItem?
    @State private var newPhoto: Data?
    @State private var removePhoto = false
    @State private var confirmDelete = false
    @State private var showPro = false
    private let onSave: ((Person) -> Void)?

    /// `onSave` runs after the person is saved, for example to add a new person to a team.
    init(person: Person, onSave: ((Person) -> Void)? = nil) {
        _person = State(initialValue: person)
        _cityQuery = State(initialValue: person.city)
        _emailsText = State(initialValue: person.emails.joined(separator: ", "))
        self.onSave = onSave
    }

    private var isNew: Bool { !model.people.contains { $0.id == person.id } }

    /// What the text in "Where they work" means right now.
    private var place: Cities.Entry {
        Cities.entry(cityQuery, savedCity: person.city, isPlaced: person.isPlaced, guess: guessedCity)
    }

    /// The person as Save would store them, or nil while the place isn't settled.
    private var placedPerson: Person? {
        var p = person
        switch place {
        case .unchanged: return p
        case .place(let c):
            p.city = c.name
            p.timeZoneID = c.timeZoneID
            return p
        case .empty, .pick, .noMatch: return nil
        }
    }

    private var placeNote: String {
        if let p = placedPerson {
            let minutes = TimeMath.offsetMinutes(of: p.timeZone, from: .current, at: .now)
            return "\(p.city): \(TimeMath.offsetWords(minutes)) of you."
        }
        switch place {
        case .pick: return "Pick a match from the list to save."
        case .noMatch: return "Try a larger city nearby, a country, or a zone like CET."
        default: return "Pick a city so \(person.firstName.isEmpty ? "they" : person.firstName) can show on the clock."
        }
    }

    private var goesByBinding: Binding<String> {
        Binding(get: { person.goesBy ?? "" },
                set: { person.goesBy = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 })
    }

    private var hasPhoto: Bool {
        newPhoto != nil || (!removePhoto && PhotoStore.image(for: person.id) != nil)
    }

    @ViewBuilder
    private var photoPreview: some View {
        if let newPhoto, let img = UIImage(data: newPhoto) {
            Image(uiImage: img).resizable().scaledToFill()
        } else if !removePhoto, let img = PhotoStore.image(for: person.id) {
            Image(uiImage: img).resizable().scaledToFill()
        } else {
            Initials(text: person.initials, size: 64)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        photoPreview
                            .frame(width: 64, height: 64)
                            .clipShape(Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 8) {
                            if model.isPro {
                                PhotosPicker(selection: $photoItem, matching: .images) {
                                    Text(hasPhoto ? "Change picture" : "Choose a picture")
                                }
                            } else {
                                Button(hasPhoto ? "Change picture" : "Choose a picture") { showPro = true }
                                    .buttonStyle(.borderless)
                            }
                            if hasPhoto {
                                Button("Remove picture", role: .destructive) {
                                    newPhoto = nil
                                    removePhoto = true
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                    .frame(minHeight: 72)
                } footer: {
                    Text(model.isPro ? "Pictures come from your Photos and stay on this iPhone."
                         : "Pictures are part of Overlap Pro. They come from your Photos and stay on this iPhone.")
                }
                Section("Name") {
                    TextField("Name", text: $person.name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    TextField("Nickname", text: goesByBinding)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Goes by")
                } footer: {
                    Text("Shown in place of their first name. Their full name and emails still match calendar invites.")
                }
                Section {
                    TextField("City or zone, like Stuttgart or CET", text: $cityQuery)
                        .autocorrectionDisabled()
                    let matches = Cities.search(cityQuery)
                    if place == .noMatch {
                        Text("No match for \u{201C}\(cityQuery.trimmingCharacters(in: .whitespaces))\u{201D}")
                            .foregroundStyle(Theme.ink)
                            .frame(minHeight: 44)
                    }
                    if !(place == .unchanged && matches.count == 1) {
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
                    Text(placeNote)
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
                            confirmDelete = true
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .navigationTitle(isNew ? "Add person" : (person.isPlaced ? "Edit person" : "Set time zone"))
            .sheet(isPresented: $showPro) { ProSheet(reason: "Add pictures") }
            .confirmationDialog("Delete \(person.shownName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.delete(person.id)
                    dismiss()
                }
            } message: {
                Text("They come off every team, and their picture is removed. This can't be undone.")
            }
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: place == .noMatch) { _, missing in
                if missing { AccessibilityNotification.Announcement("No match. \(placeNote)").post() }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), UIImage(data: data) != nil {
                        newPhoto = data
                        removePhoto = false
                    }
                }
            }
            .onAppear {
                // Someone added from an invite: start the city search at the zone their own invites use, if any.
                if !person.isPlaced, cityQuery.isEmpty,
                   let tz = model.zoneHint(email: person.emails.first, name: person.name) {
                    cityQuery = Cities.displayName(for: tz)
                    guessedCity = cityQuery
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard var person = placedPerson else { return }
                        person.name = person.name.trimmingCharacters(in: .whitespaces)
                        person.emails = emailsText
                            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" })
                            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                            .filter { $0.contains("@") }
                        model.save(person)
                        if let newPhoto {
                            model.setPhoto(newPhoto, for: person.id)
                        } else if removePhoto {
                            model.removePhoto(for: person.id)
                        }
                        onSave?(person)
                        dismiss()
                    }
                    .disabled(person.name.trimmingCharacters(in: .whitespaces).isEmpty || placedPerson == nil)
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
