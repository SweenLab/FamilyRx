import SwiftUI

@main
struct FamilyRxApp: App {
    @State private var store = AppStore()
    @AppStorage("appearance") private var appearance = Appearance.dark.rawValue
    var body: some Scene {
        WindowGroup {
            RootView(store: store)
                .tint(FamilyTheme.orange)
                .preferredColorScheme((Appearance(rawValue: appearance) ?? .dark).scheme)
        }
        #if os(macOS)
        .defaultSize(width: 1050, height: 730)
        #endif
        #if os(macOS)
        Settings {
            PreferencesView(store: store)
                .frame(width: 450)
                .padding()
                .tint(FamilyTheme.orange)
                .preferredColorScheme((Appearance(rawValue: appearance) ?? .dark).scheme)
        }
        #endif
    }
}

struct RootView: View {
    let store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        Group {
            if store.account == nil { LoginView(store: store) }
            else { AppShell(store: store).id(store.sessionID) }
        }
        #if os(iOS)
        .overlay {
            if scenePhase != .active {
                ZStack { FamilyTheme.charcoal.ignoresSafeArea(); Brand().foregroundStyle(.white) }
                    .accessibilityHidden(true)
            }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, store.account != nil { Task { await store.refresh() } }
        }
        #if os(macOS)
        .frame(minWidth: 700, minHeight: 530)
        #endif
    }
}
