import SwiftUI

// ============================================================================
// GlassCore — surface de verre qui choisit l'implémentation selon l'OS.
//
//   iOS 26+  → `.glassEffect` natif
//   avant 26 → faux verre dessiné (flou + teinte + reflet + bord + ombre)
//
// Même logique que GlassBackgroundView de Telegram, en SwiftUI pur.
// ============================================================================

// MARK: - 1. Quelle implémentation ?

extension EnvironmentValues {
    /// Force le fallback même sur iOS 26+. Seul moyen de tester le chemin
    /// "ancien iOS" sur un simulateur récent.
    @Entry public var glassForceFallback: Bool = false
}

public enum GlassImpl: String, Sendable {
    case native = "NATIVE · glassEffect"
    case fallback = "FALLBACK · material dessiné"

    public static func resolve(forceFallback: Bool = false) -> GlassImpl {
        if #available(iOS 26.0, *), !forceFallback { return .native }
        return .fallback
    }

    /// Natif: `GlassEffectContainer`. Fallback: fusion dessinée par `GlassGroup`.
    public var mergesShapes: Bool { true }
}

// MARK: - 2. Teinte

/// Les modes de teinte du verre. `custom` accepte n'importe quelle couleur.
public enum GlassTint: Hashable {
    case panel          // voile blanc quasi invisible (barres, panneaux)
    case untinted       // aucune teinte
    case clear          // sombre: voile noir 28% pour garder le contraste
    case custom(Color)

    public func color(isDark: Bool) -> Color? {
        switch self {
        case .panel:         return Color.white.opacity(isDark ? 0.025 : 0.1)
        case .untinted:      return nil
        case .clear:         return isDark ? Color.black.opacity(0.28) : nil
        case .custom(let c): return c
        }
    }
}

// MARK: - 3. Ressort

public enum GlassSpring {
    /// Avant iOS 26: très amorti (mass 3 / stiffness 1000 / damping 500).
    public static let legacy = Animation.interpolatingSpring(mass: 3, stiffness: 1000, damping: 500)
    /// iOS 26+: plus vif, léger rebond (mass 1 / stiffness 555 / damping 47).
    public static let ios26 = Animation.interpolatingSpring(mass: 1, stiffness: 555.027, damping: 47.118)
}

extension Animation {
    /// Le ressort "glass" correct pour l'OS courant.
    public static var glass: Animation {
        if #available(iOS 26.0, *) { return GlassSpring.ios26 }
        return GlassSpring.legacy
    }
}

// MARK: - 4. La surface de verre

struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: GlassTint
    let interactive: Bool
    let clearVariant: Bool

    @Environment(\.glassForceFallback) private var forceFallback
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let isDark = scheme == .dark
        if #available(iOS 26.0, *), !forceFallback {
            // `regular` = givré, lisible. `clear` = presque transparent, plus de réfraction.
            let base: Glass = clearVariant ? .clear : .regular
            content.glassEffect(
                base.tint(tint.color(isDark: isDark)).interactive(interactive),
                in: shape
            )
        } else {
            content.modifier(FallbackGlass(shape: shape, tint: tint, interactive: interactive,
                                            isDark: isDark, clear: clearVariant))
        }
    }
}

extension View {
    /// Dessine `shape` en verre derrière la vue.
    /// - Parameters:
    ///   - tint: teinte du verre.
    ///   - interactive: effet de press et d'étirement au drag (natif, ou reproduit en fallback).
    ///   - clear: variante `clear` du natif (plus transparente).
    public func glassSurface<S: InsettableShape>(
        _ shape: S,
        tint: GlassTint = .panel,
        interactive: Bool = false,
        clear: Bool = false
    ) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive, clearVariant: clear))
    }
}

// MARK: - 5. Le fallback dessiné

/// Fond → teinte → reflet → bord lumineux → ombre. Le fond est réfracté par `LiquidBackdrop`
/// (API privées), ou simplement flouté avec `.glassRefraction(false)`.
struct FallbackGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: GlassTint
    let interactive: Bool
    let isDark: Bool
    var clear = false

    /// Déplacement du doigt pendant l'appui; nil au repos. Le retour rebondit.
    @State private var drag: CGSize?
    @State private var size = CGSize.zero
    @Environment(\.glassInFallbackGroup) private var inGroup
    @Environment(\.glassRefraction) private var refraction
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var refracts: Bool {
        refraction && !reduceTransparency && LiquidBackdrop<S>.isAvailable
    }

    func body(content: Content) -> some View {
        content
            // Dans un `GlassGroup`, la forme ne se dessine pas: elle s'annonce au groupe,
            // qui peint un seul verre pour toutes (et les fait fusionner).
            .anchorPreference(key: GlassBlobKey.self, value: .bounds) { anchor in
                inGroup ? [GlassBlob(bounds: anchor,
                                     path: { shape.path(in: $0) },
                                     tint: tint.color(isDark: isDark))] : []
            }
            .background {
                if !inGroup {
                    if refracts { refractiveLayers } else { blurLayers }
                }
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .scaleEffect(x: elasticScale.width, y: elasticScale.height)
            .offset(x: pull.width * 0.3, y: pull.height * 0.3)
            // Suit le doigt de près, puis rebondit davantage au relâchement.
            .animation(drag == nil ? .spring(duration: 0.45, bounce: 0.55)
                                   : .spring(duration: 0.25, bounce: 0.3), value: drag)
            .modifier(PressTracking(enabled: interactive, drag: $drag))
    }

    // MARK: Élasticité, comme le verre interactif d'iOS 26

    /// Le déplacement du doigt avec résistance: il suit au début, puis plafonne vers 80 pt.
    private var pull: CGSize {
        guard interactive, let drag else { return .zero }
        func resist(_ d: CGFloat) -> CGFloat { d / (1 + abs(d) / 80) }
        return CGSize(width: resist(drag.width), height: resist(drag.height))
    }

    /// La forme grossit à l'appui, s'allonge dans le sens du drag et s'amincit en travers.
    private var elasticScale: CGSize {
        guard interactive, drag != nil else { return CGSize(width: 1, height: 1) }
        let x = abs(pull.width) / (size.width + 120)
        let y = abs(pull.height) / (size.height + 120)
        return CGSize(width: 1.06 + x - y * 0.5, height: 1.06 + y - x * 0.5)
    }

    private var blurLayers: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            if let c = tint.color(isDark: isDark) { shape.fill(c) }
            shape.fill(LinearGradient(
                colors: [.white.opacity(isDark ? 0.10 : 0.35), .white.opacity(0.0)],
                startPoint: .top, endPoint: .bottom))
            rim
        }
        .shadow(color: .black.opacity(isDark ? 0.40 : 0.14), radius: 14, y: 6)
    }

    private var refractiveLayers: some View {
        ZStack {
            // L'ombre seule, évidée: elle ne doit pas assombrir ce que le verre réfracte.
            shape.fill(.black)
                .shadow(color: .black.opacity(isDark ? 0.45 : 0.18), radius: 14, y: 6)
                .mask {
                    Rectangle().padding(-40)
                        .overlay { shape.blendMode(.destinationOut) }
                        .compositingGroup()
                }
            LiquidBackdrop(shape: shape, clear: clear)
            if let c = tint.color(isDark: isDark) { shape.fill(c) }
            // Voile très léger: le verre reste lumineux et coloré, comme le verre système.
            if !clear {
                shape.fill((isDark ? Color.black : .white).opacity(0.10))
                // Reflet allongé près du bord haut.
                shape.inset(by: 5)
                    .fill(LinearGradient(colors: [.white.opacity(isDark ? 0.10 : 0.35), .clear],
                                         startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4)))
                    .blur(radius: 2)
            }
            shape.fill(LinearGradient(
                colors: [.white.opacity(isDark ? 0.08 : 0.18), .white.opacity(0.0)],
                startPoint: .top, endPoint: .center))
            // Reflet diffus sur l'épaisseur du bord.
            shape.strokeBorder(.white.opacity(isDark ? 0.14 : 0.35), lineWidth: 4)
                .blur(radius: 3)
                .clipShape(shape)
            rim
        }
    }

    private var rim: some View {
        shape.strokeBorder(
            LinearGradient(
                colors: [.white.opacity(isDark ? 0.40 : 0.80),
                         .white.opacity(0.05),
                         .white.opacity(isDark ? 0.18 : 0.40)],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: 1)
    }
}

// MARK: - 6. Groupe / fusion de formes

/// Natif → `GlassEffectContainer`: deux formes plus proches que `spacing` fusionnent
/// en une goutte. Fallback → fusion "metaball" dessinée (sans réfraction).
public struct GlassGroup<Content: View>: View {
    public var spacing: CGFloat
    private let content: Content
    @Environment(\.glassForceFallback) private var forceFallback

    public init(spacing: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 26.0, *), !forceFallback {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
                .environment(\.glassInFallbackGroup, true)
                .backgroundPreferenceValue(GlassBlobKey.self) { blobs in
                    MergedGlass(blobs: blobs, radius: spacing * 0.4)
                }
        }
    }
}

// MARK: Fusion en fallback

extension EnvironmentValues {
    @Entry var glassInFallbackGroup: Bool = false
}

struct GlassBlob {
    let bounds: Anchor<CGRect>
    let path: (CGRect) -> Path
    let tint: Color?
}

struct GlassBlobKey: PreferenceKey {
    static var defaultValue: [GlassBlob] { [] }
    static func reduce(value: inout [GlassBlob], nextValue: () -> [GlassBlob]) {
        value += nextValue()
    }
}

/// Un seul verre découpé par l'union "liquide" des formes: on floute leurs silhouettes puis
/// on seuille l'alpha. Deux formes proches voient leurs flous s'additionner et se relient.
private struct MergedGlass: View {
    let blobs: [GlassBlob]
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    /// Marge du dessin, pour que le flou et l'ombre ne soient pas coupés.
    private let margin: CGFloat = 40

    var body: some View {
        GeometryReader { geo in
            let paths = blobs.map { $0.path(geo[$0.bounds].offsetBy(dx: margin, dy: margin)) }
            let isDark = scheme == .dark
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                if let tint = blobs.first?.tint { Rectangle().fill(tint) }
                LinearGradient(colors: [.white.opacity(isDark ? 0.10 : 0.35), .white.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
            }
            .mask { silhouette(paths, threshold: 0.5) }
            .overlay {
                // Liseré: la silhouette moins une silhouette légèrement rétrécie.
                LinearGradient(colors: [.white.opacity(isDark ? 0.40 : 0.90),
                                        .white.opacity(isDark ? 0.10 : 0.30)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .mask {
                        silhouette(paths, threshold: 0.5)
                            .overlay { silhouette(paths, threshold: 0.56).blendMode(.destinationOut) }
                            .compositingGroup()
                    }
            }
            .compositingGroup()
            .shadow(color: .black.opacity(isDark ? 0.40 : 0.14), radius: 14, y: 6)
            .frame(width: geo.size.width + margin * 2, height: geo.size.height + margin * 2)
            .offset(x: -margin, y: -margin)
        }
        .allowsHitTesting(false)
    }

    private func silhouette(_ paths: [Path], threshold: Double) -> some View {
        Canvas { context, _ in
            context.addFilter(.alphaThreshold(min: threshold, color: .black))
            context.addFilter(.blur(radius: radius))
            context.drawLayer { layer in
                for path in paths { layer.fill(path, with: .color(.black)) }
            }
        }
    }
}

// MARK: - Previews

private struct PreviewBackdrop: View {
    var body: some View {
        LinearGradient(colors: [.pink, .orange, .teal, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { _ in
                        Text("GLASS KIT GLASS KIT").font(.system(size: 34, weight: .black)).opacity(0.25)
                    }
                }
            }
            .ignoresSafeArea()
    }
}

#Preview("GlassSurface · natif") {
    ZStack {
        PreviewBackdrop()
        VStack(spacing: 24) {
            Text("Panel").padding(24).glassSurface(Capsule())
            Text("Clear").padding(24).glassSurface(Capsule(), tint: .untinted, clear: true)
            Text("Custom").padding(24).glassSurface(Capsule(), tint: .custom(.blue.opacity(0.3)), interactive: true)
        }
    }
}

#Preview("GlassSurface · fallback") {
    ZStack {
        PreviewBackdrop()
        VStack(spacing: 24) {
            Text("Panel").padding(24).glassSurface(Capsule())
            Text("Custom").padding(24).glassSurface(Capsule(), tint: .custom(.blue.opacity(0.3)), interactive: true)
        }
    }
    .environment(\.glassForceFallback, true)
}

#Preview("GlassGroup · fusion") {
    ZStack {
        PreviewBackdrop()
        GlassGroup(spacing: 40) {
            HStack(spacing: 10) {
                Color.clear.frame(width: 90, height: 90).glassSurface(Circle(), tint: .untinted, clear: true)
                Color.clear.frame(width: 170, height: 90).glassSurface(Capsule(), tint: .untinted, clear: true)
            }
        }
    }
}

// MARK: - Suivi du doigt, sans voler le tap

/// Publie le déplacement du doigt pendant l'appui (nil au repos).
///
/// Un `DragGesture(minimumDistance: 0)` posé dans le label d'un `Button` avale le tap: le bouton
/// ne se déclenche plus. Sur iOS 18+, un recognizer UIKit observe le doigt à côté de tout le
/// reste. Sur iOS 17, le drag ne démarre qu'après quelques points: le tap passe, mais la forme
/// ne grossit qu'une fois le doigt en mouvement.
private struct PressTracking: ViewModifier {
    let enabled: Bool
    @Binding var drag: CGSize?

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(PressObserver(enabled: enabled, drag: $drag))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { drag = $0.translation }
                    .onEnded { _ in drag = nil },
                including: enabled ? .all : .subviews)
        }
    }
}

@available(iOS 18.0, *)
private struct PressObserver: UIGestureRecognizerRepresentable {
    let enabled: Bool
    @Binding var drag: CGSize?

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = recognizer.location(in: nil)
        switch recognizer.state {
        case .began:
            context.coordinator.start = point
            drag = .zero
        case .changed:
            let start = context.coordinator.start
            drag = CGSize(width: point.x - start.x, height: point.y - start.y)
        default:
            drag = nil
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start = CGPoint.zero

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
