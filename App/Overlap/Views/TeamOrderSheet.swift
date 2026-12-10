import SwiftUI

/// Drag teams into the order their buttons should appear across the top.
struct TeamOrderSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.teams) { t in
                        HStack {
                            Text(t.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text(t.memberIDs.count == 1 ? "1 person" : "\(t.memberIDs.count) people")
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(minHeight: 44)
                    }
                    .onMove { source, destination in
                        model.moveTeams(from: source, to: destination)
                    }
                } footer: {
                    Text("Drag the handles to change the order of the team buttons. The first team is on the left.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder teams")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
