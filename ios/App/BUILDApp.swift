import SwiftUI
import UIKit

@main
struct BUILDApp: App {
    @State private var store = TrainingStore()
    @AppStorage("build.appearance") private var appearance = Appearance.system.rawValue
    var body: some Scene {
        WindowGroup {
            RootView().environment(store)
                .background(WindowAppearance(appearance: Appearance(rawValue: appearance) ?? .system))
                .tint(BuildDesign.accent)
                .sensoryFeedback(.success, trigger: store.revision)
        }
    }
}

private struct WindowAppearance: UIViewRepresentable {
    let appearance: Appearance

    func makeUIView(context: Context) -> AppearanceView {
        let view = AppearanceView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: AppearanceView, context: Context) {
        switch appearance {
        case .system: view.style = .unspecified
        case .light: view.style = .light
        case .dark: view.style = .dark
        }
    }

    final class AppearanceView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { applyStyle() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyStyle()
        }

        private func applyStyle() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            // A window override covers presented sheets; unspecified restores live system appearance.
            window.overrideUserInterfaceStyle = style
        }
    }
}

struct RootView: View {
    @Environment(TrainingStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var settings = false
    var body: some View {
        Group {
            if store.plan == nil {
                NavigationStack { WelcomeView().toolbar { settingsButton } }
            } else {
                TabView {
                    Tab("Home", systemImage: "house") { NavigationStack { HomeView().toolbar { settingsButton } } }
                    Tab("Plan", systemImage: "calendar") { NavigationStack { PlanView().toolbar { settingsButton } } }
                    Tab("Review", systemImage: "checkmark.circle") { NavigationStack { RunsView().toolbar { settingsButton } } }
                    Tab("Progress", systemImage: "chart.xyaxis.line") { NavigationStack { ProgressView().toolbar { settingsButton } } }
                }
            }
        }
        .sheet(isPresented: $settings) { NavigationStack { SettingsView() } }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Sync on launch and whenever BUILD comes back to the front, at most every 10 minutes.
            guard phase == .active, store.hasSyncCode, Date().timeIntervalSince(store.lastSync ?? .distantPast) > 600 else { return }
            Task { await store.syncGarmin() }
        }
    }
    @ToolbarContentBuilder private var settingsButton: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Settings", systemImage: "gearshape") { settings = true }
        }
    }
}

struct WelcomeView: View {
    @Environment(TrainingStore.self) private var store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                Text("BUILD").font(.system(size: 60, weight: .bold, design: .serif)).tracking(-3).foregroundStyle(BuildDesign.accent)
                Spacer(minLength: 28)
                Text("Marathon training").font(BuildDesign.title(44))
                Text("Import a plan to begin.").foregroundStyle(.secondary)
                ImportControl(title: "Import plan", prominent: true)
                ImportControl(title: "Restore BUILD backup", prominent: false)
                if let issue = store.loadingIssue { Text(issue).font(.footnote).foregroundStyle(.red) }
                Text("Training stays on this iPhone. Export a backup before moving devices.").font(.footnote).foregroundStyle(.secondary)
            }.padding(32).frame(maxWidth: 600, alignment: .leading)
        }
        .buildPage()
        .navigationTitle("")
    }
}
