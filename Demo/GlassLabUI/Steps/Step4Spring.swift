import SwiftUI
import GlassKit

/// ÉTAPE 4 — Les ressorts.
/// Telegram remplace via swizzle les springs des animations de glass:
///   avant iOS 26: mass 3 / stiffness 1000 / damping 500  (amorti, sans rebond)
///   iOS 26+:      mass 1 / stiffness 555 / damping 47    (vif, léger rebond)
/// En SwiftUI on n'a pas besoin de swizzle: on choisit l'Animation. `Animation.glass`
/// fait le choix par OS; ici on met les deux côte à côte.
struct Step4Spring: View {
    @State private var moved = false

    var body: some View {
        StepScaffold(
            title: "4 · Ressorts",
            note: "Appuie sur Animer. Haut: ressort < iOS 26. Bas: ressort iOS 26 (dépasse légèrement la cible). Courbes identiques quel que soit l'OS réel.",
            stage: {
                VStack(alignment: .leading, spacing: 40) {
                    row("< iOS 26", animation: GlassSpring.legacy)
                    row("iOS 26+", animation: GlassSpring.ios26)
                }
                .padding(.horizontal, 24)
            },
            controls: {
                Button("Animer") { moved.toggle() }
                    .buttonStyle(.borderedProminent)
            })
    }

    private func row(_ label: String, animation: Animation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption.bold())
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.1)).frame(height: 4)
                Color.clear
                    .frame(width: 56, height: 56)
                    .glassSurface(Circle())
                    .offset(x: moved ? 220 : 0)
                    .animation(animation, value: moved)
            }
        }
    }
}

#Preview("Step4Spring") {
    NavigationStack { Step4Spring() }
}
