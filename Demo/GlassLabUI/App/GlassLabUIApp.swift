import SwiftUI
import GlassKit

@main
struct GlassLabUIApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}

/// Une étape = un concept de la logique de glass de Telegram.
struct RootView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Étape par étape") {
                    NavigationLink("1 · Natif ou fallback selon l'OS") { Step1OSSelection() }
                    NavigationLink("2 · Teintes et press interactif") { Step2Tint() }
                    NavigationLink("3 · Groupe et fusion de formes") { Step3Merge() }
                    NavigationLink("4 · Ressorts par version d'iOS") { Step4Spring() }
                    NavigationLink("5 · Tab bar + lentille liquide") { Step5TabBar() }
                    NavigationLink("6 · TabView natif ou GlassKit") { Step6NativeTabs() }
                }
            }
            .navigationTitle("GlassLabUI")
        }
    }
}

#Preview("RootView") {
    RootView()
}
