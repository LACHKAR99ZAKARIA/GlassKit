import SwiftUI
import GlassKit

/// Fond animé coloré: le glass n'a rien à montrer sans contenu derrière lui.
struct BlobBackdrop: View {
    var grid = false
    @Environment(\.colorScheme) private var scheme
    private let colors: [Color] = [.pink, .orange, .teal, .indigo, .green, .purple]

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(white: 0.08) : Color(white: 0.93))
            // Du texte derrière, pour voir flou et réfraction sur des détails fins.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<8, id: \.self) { _ in
                    Text("GLASS LAB GLASS LAB GLASS")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(.primary.opacity(0.18))
                        .lineLimit(1)
                }
            }
            if grid {
                // Grille type "keynote": le verre y déforme les lignes (réfraction visible).
                Canvas { ctx, size in
                    var path = Path()
                    var x: CGFloat = 0
                    while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += 40 }
                    var y: CGFloat = 0
                    while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += 40 }
                    ctx.stroke(path, with: .color(.gray.opacity(0.55)), lineWidth: 1.5)
                }
            }
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    for (i, color) in colors.enumerated() {
                        let k = Double(i)
                        let x = size.width * (0.5 + 0.38 * sin(t * 0.35 + k * 1.7))
                        let y = size.height * (0.5 + 0.38 * cos(t * 0.27 + k * 2.3))
                        let r = 46 + 14 * sin(t * 0.5 + k)
                        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                                 with: .color(color))
                    }
                }
            }
        }
    }
}

/// Cadre commun à chaque étape: une scène (le glass sur le fond) + des réglages
/// + le statut qui dit QUEL chemin de code est actif.
struct StepScaffold<Stage: View, Controls: View>: View {
    let title: String
    let note: String
    var gridBackdrop = false
    @ViewBuilder var stage: Stage
    @ViewBuilder var controls: Controls

    @State private var dark = false
    @State private var forceFallback = false

    var body: some View {
        VStack(spacing: 0) {
            stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { BlobBackdrop(grid: gridBackdrop) }
                .clipped()

            VStack(alignment: .leading, spacing: 10) {
                Text("iOS \(UIDevice.current.systemVersion) · \(GlassImpl.resolve(forceFallback: forceFallback).rawValue) · fusion \(GlassImpl.resolve(forceFallback: forceFallback).mergesShapes ? "oui" : "non")")
                    .font(.caption.monospaced())
                Text(note).font(.footnote).foregroundStyle(.secondary)
                Toggle("Forcer le fallback (simule iOS < 26)", isOn: $forceFallback)
                Toggle("Mode sombre", isOn: $dark)
                controls
            }
            .padding()
            .background(.regularMaterial)
        }
        .environment(\.glassForceFallback, forceFallback)
        .preferredColorScheme(dark ? .dark : .light)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("BlobBackdrop") { BlobBackdrop() }
#Preview("BlobBackdrop · grille · sombre") { BlobBackdrop(grid: true).preferredColorScheme(.dark) }
#Preview("StepScaffold") {
    NavigationStack {
        StepScaffold(title: "Exemple", note: "Cadre commun des étapes.", stage: {
            Text("Glass").padding(24).glassSurface(Capsule())
        }, controls: { EmptyView() })
    }
}
