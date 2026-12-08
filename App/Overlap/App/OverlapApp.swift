import SwiftUI

@main
struct OverlapApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.light)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "calendar") }
            PeopleView()
                .tabItem { Label("People", systemImage: "person.2") }
            FindTimeSheet(meeting: nil, asTab: true)
                .tabItem { Label("Find a time", systemImage: "clock.badge.checkmark") }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
    }
}
