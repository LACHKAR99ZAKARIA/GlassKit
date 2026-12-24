import SwiftUI

/// Quelle barre d'onglets afficher.
public enum GlassTabBarStyle: Sendable {
    /// iOS 26+: la barre système (`TabView`). Avant iOS 26: la barre de GlassKit.
    case automatic
    /// Même choix que `.automatic` (réservé pour que `.automatic` puisse évoluer).
    case native
    /// Toujours la barre de GlassKit, sur toutes les versions d'iOS.
    case custom
}

/// Conteneur d'onglets: contenu + barre.
///
/// - Style natif (iOS 26+): un vrai `TabView` système, avec sa lentille, la minimisation au
///   scroll, la sidebar iPad, etc. `.tint(_:)` colore l'onglet sélectionné.
/// - Style `.custom` (et avant iOS 26): `GlassTabBar` en overlay en bas du contenu.
///
/// ```swift
/// GlassTabView(items: items, selection: $tab) { id in
///     switch id { case 0: Chats(); default: Settings() }
/// }
/// .glassTabBarStyle(.automatic)   // valeur par défaut
/// ```
///
/// En natif, `glassTabBarColors` et `compact` ne s'appliquent pas (le système décide), et une
/// icône `.custom { vue }` est figée en image (elle garde la couleur de l'onglet).
/// `glassForceFallback` force aussi la barre GlassKit, pour tester sur un simulateur récent.
public struct GlassTabView<Content: View>: View {
    private let items: [GlassTabItem]
    @Binding private var selection: Int
    private let compact: Bool
    private let content: (Int) -> Content

    @Environment(\.glassTabBarStyle) private var style
    @Environment(\.glassForceFallback) private var forceFallback
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var minimizer = GlassTabBarMinimizer()
    @State private var navigation = NavigationReset()
    @Environment(\.glassTabReselect) private var onReselect

    public init(items: [GlassTabItem],
                selection: Binding<Int>,
                compact: Bool = false,
                @ViewBuilder content: @escaping (Int) -> Content) {
        self.items = items
        self._selection = selection
        self.compact = compact
        self.content = content
    }

    /// Vrai si la barre système est utilisée avec ces réglages.
    private var usesNative: Bool {
        if #available(iOS 26.0, *) { return style != .custom && !forceFallback }
        return false
    }

    public var body: some View {
        tabs.environment(\.glassTabBarMinimizer, minimizer)
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 26.0, *), usesNative {
            NativeTabs(items: items, selection: $selection, content: content)
        } else {
            // La barre RÉSERVE sa place (au lieu d'être posée par-dessus): les `safeAreaInset` /
            // `safeAreaBar` du contenu s'empilent au-dessus d'elle, et le scroll passe dessous.
            // iPad: en haut et centrée, comme le système. iPhone: en bas.
            let isPad = horizontalSize == .regular && verticalSize == .regular
            ZStack(alignment: isPad ? .top : .bottom) {
                // Hauteur réservée = barre + ses marges verticales.
                let reserved: CGFloat = (isPad ? 48 : compact ? 52 : 64) + 16
                TabHost(ids: items.map(\.id), selection: selection, insets: UIEdgeInsets(top: isPad ? reserved : 0, left: 0,
                                                  bottom: isPad ? 0 : reserved, right: 0),
                        content: content,
                        navigation: navigation)
                    .ignoresSafeArea()
                GlassTabBar(items: items, selection: $selection, compact: compact)
                    .onGlassTabReselect { id in
                        navigation.popToRoot()
                        onReselect?(id)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
        }
    }
}

/// Un contrôleur UIKit par onglet, créé à la première visite puis conservé: chaque onglet garde
/// son défilement, sa navigation et ses `@State`, comme dans un `TabView`.
///
/// Passer par UIKit permet aussi d'ajouter des marges de sécurité: un `safeAreaInset` SwiftUI
/// posé à l'extérieur n'atteint pas les pages d'une `NavigationStack`, `additionalSafeAreaInsets`
/// si, donc les `safeAreaInset` / `safeAreaBar` du contenu s'empilent au-dessus de la barre.
private struct TabHost<Content: View>: UIViewControllerRepresentable {
    let ids: [Int]
    let selection: Int
    let insets: UIEdgeInsets
    let content: (Int) -> Content
    let navigation: NavigationReset

    func makeUIViewController(context: Context) -> TabContainer { TabContainer() }

    func updateUIViewController(_ container: TabContainer, context: Context) {
        let environment = context.environment
        container.show(selection, among: ids, insets: insets) { id in
            var values = environment
            values.glassTabID = id
            return AnyView(content(id).environment(\.self, values))
        }
        navigation.host = container.hosts[selection]
    }
}

private final class TabContainer: UIViewController {
    private(set) var hosts: [Int: UIHostingController<AnyView>] = [:]

    func show(_ selection: Int, among ids: [Int], insets: UIEdgeInsets, root: (Int) -> AnyView) {
        for (id, host) in hosts where !ids.contains(id) {
            host.view.removeFromSuperview()
            host.removeFromParent()
            hosts[id] = nil
        }
        if hosts[selection] == nil {
            let host = UIHostingController(rootView: root(selection))
            host.view.backgroundColor = .clear
            addChild(host)
            host.didMove(toParent: self)
            hosts[selection] = host
        }
        // Retirer la vue (et non la cacher) déclenche `onDisappear` / `onAppear`.
        for (id, host) in hosts where id != selection {
            host.view.removeFromSuperview()
        }
        // Seul l'onglet visible est reconstruit: les autres le seront à leur retour.
        guard let host = hosts[selection] else { return }
        host.rootView = root(selection)
        if host.additionalSafeAreaInsets != insets { host.additionalSafeAreaInsets = insets }
        if host.view.superview == nil {
            host.view.frame = view.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(host.view)
        }
    }
}

/// Ramène à la racine les `NavigationStack` de l'onglet affiché (elles reposent sur des
/// `UINavigationController`), sans demander à l'app de gérer un chemin.
private final class NavigationReset {
    weak var host: UIViewController?

    func popToRoot() {
        func visit(_ controller: UIViewController) {
            (controller as? UINavigationController)?.popToRootViewController(animated: true)
            controller.children.forEach(visit)
        }
        if let host { visit(host) }
    }
}

@available(iOS 26.0, *)
private struct NativeTabs<Content: View>: View {
    let items: [GlassTabItem]
    @Binding var selection: Int
    let content: (Int) -> Content
    @Environment(\.glassTabBarMinimizer) private var minimizer

    var body: some View {
        TabView(selection: $selection) {
            ForEach(items) { item in
                Tab(value: item.id, role: systemRole(item.role)) {
                    content(item.id).environment(\.glassTabID, item.id)
                } label: {
                    Label { Text(item.title) } icon: { nativeIcon(item.icon) }
                }
            }
        }
        .tabBarMinimizeBehavior(minimizer.enabledTabs.contains(selection) ? .onScrollDown : .never)
    }

    /// iOS 27 garde `.search` dans la capsule: c'est `.prominent` qui l'en détache,
    /// comme la bulle de la barre GlassKit.
    private func systemRole(_ role: GlassTabRole?) -> TabRole? {
        guard role == .search else { return nil }
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return .prominent }
        #endif
        return .search
    }

    @ViewBuilder
    private func nativeIcon(_ icon: GlassTabIcon) -> some View {
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
        case .asset(let name, let bundle):
            Image(name, bundle: bundle)
        case .image(let image):
            image
        case .view(let view):
            SnapshotIcon(view: view)
        }
    }
}

/// Fige une vue SwiftUI en image `template` pour la barre système (qui n'accepte que des images).
@available(iOS 26.0, *)
private struct SnapshotIcon: View {
    let view: AnyView
    @Environment(\.displayScale) private var scale

    var body: some View {
        let renderer = ImageRenderer(content:
            view.frame(width: 24, height: 24).foregroundStyle(.black))
        renderer.scale = scale
        if let ui = renderer.uiImage {
            return AnyView(Image(uiImage: ui.withRenderingMode(.alwaysTemplate)))
        }
        return AnyView(Image(systemName: "questionmark"))
    }
}

// MARK: - Réglage

extension EnvironmentValues {
    @Entry var glassTabBarStyle: GlassTabBarStyle = .automatic
}

public extension View {
    /// Choisit la barre d'un `GlassTabView`: système sur iOS 26+ (défaut), ou toujours GlassKit.
    func glassTabBarStyle(_ style: GlassTabBarStyle) -> some View {
        environment(\.glassTabBarStyle, style)
    }
}

// MARK: - Previews

private let previewTabs = [
    GlassTabItem(id: 0, title: "Chats", symbol: "bubble.left.and.bubble.right.fill"),
    GlassTabItem(id: 1, title: "Contacts", symbol: "person.2.fill"),
    GlassTabItem(id: 2, title: "Calls", icon: .custom { Circle().strokeBorder(lineWidth: 2.5) }),
    GlassTabItem(id: 3, title: "Settings", symbol: "gearshape.fill"),
]

private struct PreviewPages: View {
    let id: Int
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(0..<12, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(hue: Double(i + id * 3) * 0.09, saturation: 0.7, brightness: 0.9))
                        .frame(height: 90)
                        .overlay(Text("Onglet \(id) · \(i + 1)").font(.headline).foregroundStyle(.white))
                }
            }
            .padding(16)
        }
    }
}

#Preview("GlassTabView · automatique") {
    struct Demo: View {
        @State var tab = 0
        var body: some View { GlassTabView(items: previewTabs, selection: $tab) { PreviewPages(id: $0) } }
    }
    return Demo()
}

#Preview("GlassTabView · barre GlassKit") {
    struct Demo: View {
        @State var tab = 1
        var body: some View {
            GlassTabView(items: previewTabs, selection: $tab) { PreviewPages(id: $0) }
                .glassTabBarStyle(.custom)
        }
    }
    return Demo()
}
