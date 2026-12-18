import SwiftUI
import GlassKit

/// ÉTAPE 2 — Teinte et interactivité.
/// Telegram: `TintColor` (panel / untinted / clear / custom) et `isInteractive`.
/// Natif: `Glass.regular.tint(c).interactive()` (le système "flexe" au toucher).
/// Fallback: la teinte est un voile de couleur, le press est un scale spring.
struct Step2Tint: View {
    enum Choice: String, CaseIterable { case panel, untinted, clear, custom }
    @State private var choice: Choice = .panel
    @State private var interactive = true

    private var tint: GlassTint {
        switch choice {
        case .panel: return .panel
        case .untinted: return .untinted
        case .clear: return .clear
        case .custom: return .custom(.blue.opacity(0.35))
        }
    }

    var body: some View {
        StepScaffold(
            title: "2 · Teintes",
            note: "Touche et maintiens les formes quand 'Interactif' est actif. 'clear' ne change qu'en mode sombre (voile noir 28%).",
            stage: {
                VStack(spacing: 28) {
                    Text("Teinte: \(choice.rawValue)")
                        .font(.headline)
                        .frame(width: 240, height: 64)
                        .glassSurface(Capsule(), tint: tint, interactive: interactive)
                    Image(systemName: "paperplane.fill")
                        .font(.title)
                        .frame(width: 80, height: 80)
                        .glassSurface(Circle(), tint: tint, interactive: interactive)
                }
            },
            controls: {
                Picker("Teinte", selection: $choice) {
                    ForEach(Choice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Interactif (press)", isOn: $interactive)
            })
    }
}

#Preview("Step2Tint") {
    NavigationStack { Step2Tint() }
}
