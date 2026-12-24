import SwiftUI
import UIKit

/// La `UITabBar` du système (verre et lentille natifs sur iOS 26+), pilotée par `selection`.
/// Utilisée par `GlassTabBar` sur iOS 26+, sauf en `.glassTabBarStyle(.custom)`.
@available(iOS 26.0, *)
struct NativeTabBar: UIViewRepresentable {
    let items: [GlassTabItem]
    @Binding var selection: Int
    let compact: Bool
    let selectedColor: Color?
    let unselectedColor: Color?

    @Environment(\.displayScale) private var scale

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar()
        bar.delegate = context.coordinator
        return bar
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        context.coordinator.parent = self
        // On ne recrée les items que s'ils changent: sinon la lentille saute au lieu de glisser.
        let signature = items.map { "\($0.id)|\($0.title)|\(compact)" }
        if context.coordinator.signature != signature {
            context.coordinator.signature = signature
            bar.items = items.map { item in
                let tab = UITabBarItem(title: compact ? nil : item.title,
                                       image: image(for: item.icon), tag: item.id)
                tab.accessibilityLabel = item.title
                return tab
            }
        }
        let selected = bar.items?.first { $0.tag == selection }
        if bar.selectedItem !== selected { bar.selectedItem = selected }
        // nil = la couleur `.tint` héritée, comme un TabView.
        bar.tintColor = selectedColor.map { UIColor($0) }
        bar.unselectedItemTintColor = unselectedColor.map { UIColor($0) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITabBar, context: Context) -> CGSize? {
        let fitting = uiView.sizeThatFits(CGSize(width: proposal.width ?? 390, height: 0))
        return CGSize(width: proposal.width ?? fitting.width, height: fitting.height)
    }

    private func image(for icon: GlassTabIcon) -> UIImage? {
        switch icon {
        case .symbol(let name): return UIImage(systemName: name)
        case .asset(let name, let bundle):
            return UIImage(named: name, in: bundle, with: nil)?.withRenderingMode(.alwaysTemplate)
        case .image(let image): return snapshot(image.resizable().scaledToFit())
        case .view(let view): return snapshot(view)
        }
    }

    /// `UITabBarItem` n'accepte que des images: on fige la vue en image `template`.
    private func snapshot<V: View>(_ view: V) -> UIImage? {
        let renderer = ImageRenderer(content: view.frame(width: 24, height: 24).foregroundStyle(.black))
        renderer.scale = scale
        return renderer.uiImage?.withRenderingMode(.alwaysTemplate)
    }

    final class Coordinator: NSObject, UITabBarDelegate {
        var parent: NativeTabBar
        var signature: [String] = []

        init(_ parent: NativeTabBar) { self.parent = parent }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            parent.selection = item.tag
            // Si le binding refuse le changement, on revient sur l'onglet réellement sélectionné.
            tabBar.selectedItem = tabBar.items?.first { $0.tag == parent.selection }
        }
    }
}
