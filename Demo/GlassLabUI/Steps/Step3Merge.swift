import SwiftUI
import GlassKit

/// ÉTAPE 3 — Groupes de glass.
/// Telegram: `GlassBackgroundContainerView` (mergesShapes seulement en natif).
/// Natif: `GlassEffectContainer(spacing:)`: deux formes plus proches que `spacing`
/// fusionnent en une goutte. Fallback: fusion "metaball" dessinée par GlassGroup.
struct Step3Merge: View {
    @State private var distance: Double = 120

    var body: some View {
        StepScaffold(
            title: "3 · Fusion",
            note: "Réduis la distance sous 40 pt (le spacing du groupe): les formes fusionnent (natif: avec réfraction; fallback: dessiné).",
            gridBackdrop: true,
            stage: {
                GlassGroup(spacing: 40) {
                    HStack(spacing: distance) {
                        // `clear` + sans teinte = le rendu "goutte" de la keynote.
                        Color.clear
                            .frame(width: 90, height: 90)
                            .glassSurface(Circle(), tint: .untinted, clear: true)
                        Color.clear
                            .frame(width: 170, height: 90)
                            .glassSurface(Capsule(), tint: .untinted, clear: true)
                    }
                }
                .animation(.glass, value: distance)
            },
            controls: {
                HStack {
                    Text("Distance")
                    Slider(value: $distance, in: -20...160)
                }
            })
    }
}

#Preview("Step3Merge") {
    NavigationStack { Step3Merge() }
}
