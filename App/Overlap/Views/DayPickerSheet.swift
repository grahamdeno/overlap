import SwiftUI

/// Apple's calendar, for jumping the ruler to another day. Today goes back to the current time.
struct DayPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var day: Date
    private let range: ClosedRange<Date>
    /// Called with the picked day, or nil for Today.
    private let onPick: (Date?) -> Void

    init(day: Date, range: ClosedRange<Date>, onPick: @escaping (Date?) -> Void) {
        _day = State(initialValue: day)
        self.range = range
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Day", selection: $day, in: range, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Theme.accent)
                    .padding(.horizontal, 16)
                Text("The times move to this day at the same time of day.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Pick a day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Today") {
                        onPick(nil)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onPick(day)
                        dismiss()
                    }
                }
            }
        }
    }
}
