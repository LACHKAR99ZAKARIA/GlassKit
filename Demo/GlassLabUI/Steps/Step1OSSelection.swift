import SwiftUI
import GlassKit

/// ÉTAPE 1 — La décision de base.
/// Telegram: `if #available(iOS 26) && !useCustomGlassImpl` → UIGlassEffect, sinon LegacyGlassView.
/// Ici: `GlassSurface` fait exactement ce test. Bascule "Forcer le fallback" pour comparer
/// les deux rendus sur le même iOS. Ce qui change: réfraction + lumière adaptative (natif)
/// contre simple flou + bord lumineux (fallback).
struct Step1OSSelection: View {
    var body: some View {
        StepScaffold(
            title: "1 · Natif ou fallback",
            note: "Le test #available(iOS 26) est fait à chaque rendu dans GlassSurface. Compare les deux modes: seul le natif réfracte le fond.",
            stage: {
                VStack(spacing: 28) {
                    Text("Glass")
                        .font(.title2.bold())
                        .frame(width: 220, height: 64)
                        .glassSurface(Capsule())
                    Image(systemName: "heart.fill")
                        .font(.title)
                        .frame(width: 72, height: 72)
                        .glassSurface(Circle())
                    Text("Carte")
                        .frame(width: 260, height: 100)
                        .glassSurface(RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
            },
            controls: { EmptyView() })
    }
}

#Preview("Step1OSSelection") {
    NavigationStack { Step1OSSelection() }
}
