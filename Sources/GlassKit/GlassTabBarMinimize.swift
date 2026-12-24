import SwiftUI

/// État partagé entre le contenu qui défile et la barre.
@Observable
final class GlassTabBarMinimizer {
    var isMinimized = false
    /// Un contenu a demandé le repli: le `TabView` natif active alors le sien.
    var isEnabled = false
}

private struct GlassTabBarMinimizerKey: EnvironmentKey {
    /// Partagé par défaut: un `GlassTabBar` posé à côté d'un `ScrollView` marche sans réglage.
    /// (`GlassTabView` crée le sien.)
    static let defaultValue = GlassTabBarMinimizer()
}

extension EnvironmentValues {
    var glassTabBarMinimizer: GlassTabBarMinimizer {
        get { self[GlassTabBarMinimizerKey.self] }
        set { self[GlassTabBarMinimizerKey.self] = newValue }
    }
}

public extension View {
    /// À poser sur un `ScrollView` / `List`: la tab bar se replie en une bulle quand on descend,
    /// et revient quand on remonte, en haut de liste ou au tap sur la bulle. iPhone seulement,
    /// comme la barre système.
    func glassTabBarMinimizeOnScroll(_ enabled: Bool = true) -> some View {
        modifier(MinimizeOnScroll(enabled: enabled))
    }
}

private struct MinimizeOnScroll: ViewModifier {
    let enabled: Bool
    @Environment(\.glassTabBarMinimizer) private var minimizer

    func body(content: Content) -> some View {
        tracked(content)
            .onAppear { minimizer.isEnabled = enabled }
            .onChange(of: enabled) { _, new in
                minimizer.isEnabled = new
                if !new { minimizer.isMinimized = false }
            }
            .onDisappear { minimizer.isMinimized = false }
    }

    @ViewBuilder
    private func tracked(_ content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                // Position bornée: le rebond en haut et en bas ne compte pas.
                let insets = geometry.contentInsets
                let end = geometry.contentSize.height + insets.top + insets.bottom - geometry.containerSize.height
                return min(max(geometry.contentOffset.y + insets.top, 0), max(end, 0))
            } action: { old, new in
                if new <= 0 {
                    set(false)
                } else if abs(new - old) > 1 {
                    set(new > old)
                }
            }
        } else {
            // iOS 17: pas de géométrie de défilement, on suit le sens du doigt.
            content.simultaneousGesture(
                DragGesture(minimumDistance: 12).onChanged { value in
                    if abs(value.translation.height) > abs(value.translation.width) {
                        set(value.translation.height < 0)
                    }
                })
        }
    }

    private func set(_ minimized: Bool) {
        let value = enabled && minimized
        if minimizer.isMinimized != value { minimizer.isMinimized = value }
    }
}
