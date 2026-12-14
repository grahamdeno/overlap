import SwiftUI
import UIKit

@main
struct OverlapApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system.rawValue

    var body: some View {
        // 0.6: one screen. Today, People and Find a time are no longer shown (Graham, Dec 10 2026).
        TeamClockView()
        .onAppear { applyAppearance() }
        .onChange(of: appearance) { _, _ in applyAppearance() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh(); applyAppearance() }
            if phase == .background { model.updateWidget() }
        }
    }

    /// Sets the style on the window itself so sheets follow it too, and Match iPhone reliably returns to the system setting.
    private func applyAppearance() {
        let style = UIUserInterfaceStyle(rawValue: (Appearance(rawValue: appearance) ?? .system).interfaceStyleRaw) ?? .unspecified
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
