import SwiftUI

// ============================================================================
// GlassTabBar — la logique de TabBarComponent + LiquidLens + TabSelectionRecognizer.
//
//  • Une capsule de glass (la barre) avec les onglets comme contenu.
//  • Une lentille de glass `clear` par-dessus: PAS de copie des icônes, le verre natif
//    réfracte les vrais libellés qui sont dessous.
//  • Effet "chewing-gum": la lentille a deux bords. Le bord AVANT suit le doigt tout
//    de suite, le bord ARRIÈRE le rattrape avec un ressort mou. Entre les deux, la
//    lentille s'étire (et s'aplatit un peu); à l'arrêt elle reprend sa forme.
//  • Un seul geste pour tap ET drag (TabSelectionRecognizer).
// ============================================================================

/// Icône d'un onglet. Elle prend la couleur de l'onglet (sélectionné / non sélectionné)
/// comme un SF Symbol: les images sont rendues en `template`.
public enum GlassTabIcon {
    /// Un SF Symbol.
    case symbol(String)
    /// Une image d'un catalogue d'assets (`bundle: nil` = bundle principal).
    case asset(String, bundle: Bundle? = nil)
    /// Une `Image` SwiftUI déjà construite.
    case image(Image)
    /// N'importe quelle vue (forme dessinée, Canvas...). Elle hérite de la couleur de l'onglet
    /// via `foregroundStyle` et occupe une zone de 24 × 24 pt.
    case view(AnyView)

    /// Icône dessinée en SwiftUI.
    /// ```swift
    /// .custom { Circle().strokeBorder(lineWidth: 2.5) }
    /// ```
    public static func custom<V: View>(@ViewBuilder _ content: () -> V) -> GlassTabIcon {
        .view(AnyView(content()))
    }
}

/// Rôle particulier d'un onglet, comme `TabRole`.
public enum GlassTabRole: Sendable {
    /// Recherche: affichée dans sa propre bulle, à droite de la barre.
    case search
}

public struct GlassTabItem: Identifiable {
    public let id: Int
    public let title: String
    public let icon: GlassTabIcon
    public let role: GlassTabRole?

    /// Onglet avec une icône quelconque (`.symbol`, `.asset`, `.image`, `.custom`).
    public init(id: Int, title: String, icon: GlassTabIcon, role: GlassTabRole? = nil) {
        self.id = id
        self.title = title
        self.icon = icon
        self.role = role
    }

    /// Nom du SF Symbol (compatibilité 1.0.0). Chaîne vide si l'icône n'est pas un `.symbol`.
    public var symbol: String {
        if case .symbol(let name) = icon { return name }
        return ""
    }

    /// Raccourci: un SF Symbol.
    public init(id: Int, title: String, symbol: String, role: GlassTabRole? = nil) {
        self.init(id: id, title: title, icon: .symbol(symbol), role: role)
    }

    /// Raccourci: une image d'un catalogue d'assets.
    public init(id: Int, title: String, assetName: String, bundle: Bundle? = nil,
                role: GlassTabRole? = nil) {
        self.init(id: id, title: title, icon: .asset(assetName, bundle: bundle), role: role)
    }
}

/// Fond de verre de la barre.
public enum GlassTabBarBackground: Sendable {
    /// Verre givré, lisible (défaut).
    case regular
    /// Verre clair, presque transparent: plus de réfraction, moins de lisibilité.
    case clear
    /// Verre givré teinté d'une couleur. Baisse son opacité pour garder la transparence:
    /// `.tinted(.blue.opacity(0.4))`.
    case tinted(Color)

    var isClear: Bool {
        if case .clear = self { return true }
        return false
    }

    var tint: GlassTint {
        if case .tinted(let color) = self { return .custom(color) }
        return .untinted
    }

    @available(iOS 26.0, *)
    var glass: Glass {
        switch self {
        case .regular:           return .regular
        case .clear:             return .clear
        case .tinted(let color): return .regular.tint(color)
        }
    }
}

extension EnvironmentValues {
    @Entry var glassTabBarBackground: GlassTabBarBackground = .regular
    @Entry var glassTabBarSearchBackground: GlassTabBarBackground? = nil
    @Entry var glassTabBarSelectedColor: Color? = nil
    @Entry var glassTabBarUnselectedColor: Color? = nil
    @Entry var glassTabReselect: ((Int) -> Void)? = nil
}

extension View {
    /// Appelé quand on touche l'onglet DÉJÀ sélectionné de la barre GlassKit. `GlassTabView`
    /// revient de lui-même à la racine; avec un `GlassTabBar` seul, vide ta `NavigationPath` ici.
    public func onGlassTabReselect(_ action: @escaping (Int) -> Void) -> some View {
        environment(\.glassTabReselect, action)
    }

    /// Fond de la barre: `.regular` (givré, défaut), `.clear` (verre clair) ou `.tinted(couleur)`.
    /// `search` règle à part la bulle de recherche; sans lui, elle suit la barre.
    /// Sans effet sur la barre système de `GlassTabView` (le système décide).
    public func glassTabBarBackground(_ background: GlassTabBarBackground,
                                      search: GlassTabBarBackground? = nil) -> some View {
        environment(\.glassTabBarBackground, background)
            .environment(\.glassTabBarSearchBackground, search)
    }

    /// Couleurs des onglets, comme la configuration d'une `UITabBar` native.
    ///
    /// - `selected`: couleur des onglets recouverts par la bulle. Par défaut: `.tint`
    ///   (donc `.tint(.orange)` sur la barre ou un parent fonctionne comme sur un `TabView`).
    /// - `unselected`: couleur des autres onglets. Par défaut: `.primary` à 65 %.
    ///
    /// Passer `nil` laisse le défaut.
    public func glassTabBarColors(selected: Color? = nil, unselected: Color? = nil) -> some View {
        environment(\.glassTabBarSelectedColor, selected)
            .environment(\.glassTabBarUnselectedColor, unselected)
    }
}

public struct GlassTabBar: View {
    let items: [GlassTabItem]
    @Binding var selection: Int
    var compact: Bool                   // variante réduite: icônes seules

    @Environment(\.glassTabBarBackground) private var background
    @Environment(\.glassTabBarSearchBackground) private var searchOverride
    private var searchBackground: GlassTabBarBackground { searchOverride ?? background }
    @Environment(\.glassTabBarSelectedColor) private var selectedColor
    @Environment(\.glassTabBarUnselectedColor) private var unselectedColor
    @Environment(\.glassTabReselect) private var reselect

    public init(items: [GlassTabItem], selection: Binding<Int>, compact: Bool = false) {
        self.items = items
        self._selection = selection
        self.compact = compact
    }

    /// Bord "avant" (suit le doigt) et bord "arrière" (traîne), en indices d'onglet
    /// continus (0...n-1). nil = au repos sur `selection`.
    @State private var headPos: CGFloat?
    @State private var tailPos: CGFloat?
    /// La lentille est "soulevée" pendant l'appui.
    @State private var lifted = false
    /// Vrai dès que le doigt a bougé assez pour que ce soit un drag (sinon: un tap).
    @State private var isDragging = false

    private let inset: CGFloat = 4

    /// Vrai quand le verre est dessiné par GlassKit (avant iOS 26, ou forcé).
    private var drawsFallback: Bool {
        if #available(iOS 26.0, *) { return forceFallback }
        return true
    }

    /// Les onglets de la capsule; celui de recherche est à part.
    private var barItems: [GlassTabItem] { items.filter { $0.role != .search } }
    private var searchItem: GlassTabItem? { items.first { $0.role == .search } }
    /// Position de la sélection dans la capsule; nil quand c'est la recherche.
    private var selectedIndex: Int? { barItems.firstIndex { $0.id == selection } }
    private var restPosition: CGFloat { CGFloat(selectedIndex ?? 0) }

    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.verticalSizeClass) private var verticalSize
    /// Disposition iPad, comme la barre système: ajustée aux onglets, titres seuls.
    /// (Les deux dimensions "regular": un grand iPhone en paysage garde la barre iPhone.)
    private var isPadLayout: Bool { horizontalSize == .regular && verticalSize == .regular }
    private var barHeight: CGFloat { isPadLayout ? 48 : compact ? 52 : 64 }
    /// Largeur max: illimitée sur iPhone, 120 pt par onglet sur iPad.
    private var maxBarWidth: CGFloat {
        isPadLayout ? CGFloat(barItems.count) * 120 + inset * 2 : .infinity
    }

    /// Le ressort mou du bord arrière: c'est lui qui donne l'effet gomme (drag seulement).
    private static let gum = Animation.interpolatingSpring(mass: 1, stiffness: 170, damping: 15)
    /// Glissement vif et propre, identique sur toutes les versions d'iOS: tap, fin de drag,
    /// changement de sélection venu de l'extérieur. (`.glass` legacy est suramorti: ~2 s.)
    private static let slide = Animation.spring(duration: 0.22, bounce: 0.3)
    /// Distance (pt) avant qu'un appui devienne un drag.
    private static let dragThreshold: CGFloat = 6

    @Environment(\.glassTabBarStyle) private var style
    @Environment(\.glassForceFallback) private var forceFallback

    @Environment(\.glassTabBarMinimizer) private var minimizer

    /// Repliée en bulle (`glassTabBarMinimizeOnScroll`); jamais sur iPad.
    private var isMinimized: Bool { minimizer.isMinimized && !isPadLayout }

    /// Le dernier onglet de la capsule visité: c'est lui que montre la bulle pendant la recherche.
    @State private var lastBarSelection: Int?

    public var body: some View {
        HStack(spacing: 8) {
            mainBar
            if let searchItem { searchButton(searchItem) }
        }
        .background { fusionBackground }
        .animation(Self.slide, value: isMinimized)
        .onChange(of: selection, initial: true) {
            minimizer.isMinimized = false
            if selectedIndex != nil { lastBarSelection = selection }
        }
    }

    /// iOS 26+, barre GlassKit avec recherche: les deux verres (capsule et bulle) sont peints
    /// dans un même `GlassEffectContainer`, en FOND. Quand la bulle grossit sous le doigt et
    /// touche la capsule, ils fusionnent; au repos (8 pt d'écart > 6) ils restent séparés.
    /// La lentille reste au-dessus, hors du conteneur.
    private var fuses: Bool {
        if #available(iOS 26.0, *) {
            return searchItem != nil && style == .custom && !forceFallback
        }
        return false
    }

    @State private var searchPressed = false

    private var searchSide: CGFloat { isPadLayout ? 48 : compact ? 52 : 62 }

    @ViewBuilder
    private var fusionBackground: some View {
        if #available(iOS 26.0, *), fuses {
            let size = searchPressed ? searchSide * 1.3 : searchSide
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 8) {
                    Group {
                        if isMinimized {
                            Color.clear
                        } else {
                            Color.clear.glassEffect(background.glass, in: Capsule())
                        }
                    }
                    .frame(maxWidth: maxBarWidth)
                    .frame(height: barHeight)
                    Color.clear
                        .frame(width: searchSide, height: searchSide)
                        .overlay {
                            Color.clear
                                .frame(width: size, height: size)
                                .glassEffect(searchBackground.glass.interactive(), in: Circle())
                                .offset(x: searchPressed ? -6 : 0)
                        }
                }
            }
            .animation(.spring(duration: 0.3, bounce: 0.35), value: searchPressed)
        }
    }

    private func searchButton(_ item: GlassTabItem) -> some View {
        Button {
            if selection == item.id { reselect?(item.id) }
            selection = item.id
        } label: {
            iconView(item.icon)
                .foregroundStyle(selection == item.id ? selectedStyle : unselectedStyle)
        }
        .buttonStyle(FusionPressStyle(side: searchSide, background: searchBackground,
                                      drawsGlass: !fuses, isPressed: $searchPressed))
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selection == item.id ? .isSelected : [])
    }

    private var mainBar: some View {
        ZStack(alignment: .leading) {
            fullBar
                .scaleEffect(isMinimized ? 0.2 : 1, anchor: .leading)
                .opacity(isMinimized ? 0 : 1)
                .allowsHitTesting(!isMinimized)
                .accessibilityHidden(isMinimized)
            if isMinimized, let item = barItems.first(where: { $0.id == selection })
                ?? barItems.first(where: { $0.id == lastBarSelection }) ?? barItems.first {
                bubble(item).transition(.scale.combined(with: .opacity))
            }
        }
    }

    /// La barre repliée: l'onglet courant seul (pendant la recherche, le dernier visité).
    /// Un tap la redéploie.
    private func bubble(_ item: GlassTabItem) -> some View {
        Button {
            minimizer.isMinimized = false
        } label: {
            iconView(item.icon)
                .foregroundStyle(item.id == selection ? selectedStyle : unselectedStyle)
                .frame(width: 56, height: 56)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassSurface(Circle(), tint: background.tint, interactive: true, clear: background.isClear)
        .accessibilityLabel(item.title)
    }

    /// iOS 26+: la `UITabBar` du système. `.glassTabBarStyle(.custom)`, `glassForceFallback`
    /// ou un iOS antérieur: la barre dessinée par GlassKit.
    @ViewBuilder
    private var fullBar: some View {
        if #available(iOS 26.0, *), style != .custom, !forceFallback {
            // La `UITabBar` dessine sa capsule 21 pt en retrait de chaque côté et garde un vide
            // dessous: on compense pour qu'elle occupe la même place que la barre GlassKit.
            NativeTabBar(items: barItems, selection: $selection, compact: compact,
                         selectedColor: selectedColor, unselectedColor: unselectedColor)
                .padding(.horizontal, -21)
                .frame(height: 62, alignment: .top)
                .frame(maxWidth: maxBarWidth)
        } else {
            glassKitBar
        }
    }

    private var glassKitBar: some View {
        GeometryReader { geo in
            let itemWidth = (geo.size.width - inset * 2) / CGFloat(barItems.count)
            let head = headPos ?? restPosition
            let tail = tailPos ?? restPosition
            // Recherche sélectionnée: pas de lentille sur la capsule.
            let showsLens = selectedIndex != nil || isDragging || self.lifted
            let lifted = self.lifted

            // Géométrie de la gomme: la lentille couvre de min(head, tail) à max(...) + 1 onglet.
            let lo = min(head, tail)
            let stretch = abs(head - tail)                       // en largeurs d'onglet
            let growX: CGFloat = lifted ? 12 : 0
            let growY: CGFloat = lifted ? 22 : 0
            // Volume constant: plus elle s'étire, plus elle s'aplatit.
            let squash = min(stretch, 1.5) * 10
            let lensWidth = itemWidth * (1 + stretch) + growX
            let lensHeight = max(geo.size.height * 0.6, geo.size.height - inset * 2 + growY - squash)
            let lensX = inset + lo * itemWidth - growX / 2
            let lensY = (geo.size.height - lensHeight) / 2

            ZStack(alignment: .topLeading) {
                // 1. La barre, avec ses onglets pour contenu.
                // Les libellés de la barre sont ATTÉNUÉS là où passe la bulle: assez pour que le
                // verre ne déforme pas jusqu'à rendre l'icône de bord illisible, pas assez pour
                // qu'il n'ait plus rien à réfracter (la bulle perdrait son effet verre).
                barRow(selected: false, itemWidth: itemWidth, size: geo.size)
                    .mask {
                        Rectangle()
                            .overlay(alignment: .topLeading) {
                                // Retirés sous toute la bulle: c'est elle qui les dessine.
                                Capsule()
                                    .frame(width: lensWidth, height: lensHeight)
                                    .offset(x: lensX, y: lensY)
                                    .opacity(showsLens ? 1 : 0)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                    }
                    .modifier(CapsuleGlass(enabled: !fuses, background: background))

                // Soulevée: le long du bord de la bulle, les libellés restent dessous pour que
                // le verre les réfracte. Ils sont à la couleur de la sélection, pour que
                // l'image déformée ne tranche pas avec l'icône principale.
                if lifted && showsLens && !drawsFallback {
                    barRow(selected: true, itemWidth: itemWidth, size: geo.size)
                        // Resserrée autour du centre de la bulle: près du bord, ce qui est
                        // juste dehors apparaît dedans, décalé, comme à travers une lentille.
                        .scaleEffect(x: 0.8, y: 0.88, anchor: UnitPoint(
                            x: (lensX + lensWidth / 2) / geo.size.width, y: 0.5))
                        .mask(alignment: .topLeading) {
                            Capsule()
                                .overlay {
                                    Capsule()
                                        .padding(16)
                                        .blur(radius: 5)
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                                .frame(width: lensWidth, height: lensHeight)
                                .offset(x: lensX, y: lensY)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                // 2. La bulle: glass `clear` indépendant (hors de tout GlassEffectContainer,
                // qui la fusionnerait avec la barre). Son contenu = les onglets qu'elle
                // recouvre, en accent, à la même taille, nets: c'est ça qui rend lisible
                // l'icône même à moitié couverte, au bord. Taille = frame (pas de scaleEffect).
                lensContent(refracted: lifted && drawsFallback) { color in
                    ZStack(alignment: .leading) {
                        ForEach(Array(barItems.enumerated()), id: \.element.id) { index, item in
                            tabLabel(item, selected: true, color: color)
                                .frame(width: itemWidth)
                                // coordonnées de la bulle = coordonnées de la barre - son origine
                                .offset(x: (CGFloat(index) - lo) * itemWidth + growX / 2)
                        }
                    }
                    .frame(width: lensWidth, height: lensHeight, alignment: .leading)
                }
                .clipShape(Capsule())
                // Comme la barre système: au repos une simple pastille, le verre
                // n'apparaît que sous le doigt.
                .background {
                    if lifted {
                        Color.clear.glassSurface(Capsule(), tint: .untinted, clear: true)
                    } else {
                        Capsule().fill(Color.primary.opacity(0.08))
                    }
                }
                .offset(x: lensX, y: lensY)
                .opacity(showsLens ? 1 : 0)
                .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .gesture(dragGesture(itemWidth: itemWidth))
        }
        .frame(height: barHeight)
        .frame(maxWidth: maxBarWidth)
        .onChange(of: selection) { _, new in
            // Changement venu de l'extérieur (ou d'un tap, déjà géré): glissement vif.
            // Si le geste a déjà placé le bord arrière sur la cible, on n'y touche pas.
            guard let index = barItems.firstIndex(where: { $0.id == new }) else {
                tailPos = nil
                return
            }
            guard tailPos != CGFloat(index) else { return }
            withAnimation(Self.slide) { tailPos = CGFloat(index) }
        }
    }

    @ViewBuilder
    private func iconView(_ icon: GlassTabIcon) -> some View {
        let side: CGFloat = compact ? 22 : 24
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: compact ? 20 : 22, weight: .medium))
        case .asset(let name, let bundle):
            Image(name, bundle: bundle)
                .renderingMode(.template)
                .resizable().scaledToFit()
                .frame(width: side, height: side)
        case .image(let image):
            image
                .renderingMode(.template)
                .resizable().scaledToFit()
                .frame(width: side, height: side)
        case .view(let view):
            view.frame(width: side, height: side)
        }
    }

    /// Bandes du bord réfracté, du contour vers le centre: plus on est près du contour,
    /// plus le contenu est resserré, ce qui imite la courbure d'une lentille.
    private static let rim: [(inset: CGFloat, width: CGFloat, scale: CGFloat)] = [
        (0, 6, 0.68), (6, 5, 0.79), (11, 5, 0.90),
    ]

    /// Le contenu de la bulle. `refracted` (avant iOS 26, sous le doigt): net au centre;
    /// au bord, resserré avec des franges de couleur, comme le verre système.
    @ViewBuilder
    private func lensContent<Row: View>(refracted: Bool,
                                        @ViewBuilder row: @escaping (Color?) -> Row) -> some View {
        if refracted {
            ZStack {
                row(nil).mask { Capsule().inset(by: 16) }
                ForEach(Self.rim.indices, id: \.self) { index in
                    let band = Self.rim[index]
                    ZStack {
                        fringe(row(.cyan), scale: band.scale + 0.05)
                        fringe(row(.pink), scale: band.scale - 0.05)
                        fringe(row(.yellow), scale: band.scale - 0.025)
                        fringe(row(nil), scale: band.scale)
                    }
                    .mask { Capsule().inset(by: band.inset).strokeBorder(lineWidth: band.width) }
                }
            }
        } else {
            row(nil)
        }
    }

    private func fringe(_ row: some View, scale: CGFloat) -> some View {
        row.scaleEffect(x: scale, y: (1 + scale) / 2)
    }

    /// Les onglets de la capsule, d'une seule couleur.
    private func barRow(selected: Bool, itemWidth: CGFloat, size: CGSize) -> some View {
        HStack(spacing: 0) {
            ForEach(barItems) { item in
                tabLabel(item, selected: selected)
                    .frame(width: itemWidth)
            }
        }
        .padding(.horizontal, inset)
        .frame(width: size.width, height: size.height)
    }

    private func tabLabel(_ item: GlassTabItem, selected: Bool, color: Color? = nil) -> some View {
        VStack(spacing: 2) {
            if isPadLayout && !compact {
                Text(item.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
            } else {
                iconView(item.icon)
                if !compact {
                    Text(item.title).font(.system(size: 10, weight: .medium))
                }
            }
        }
        .foregroundStyle(color.map { AnyShapeStyle($0) } ?? (selected ? selectedStyle : unselectedStyle))
    }

    /// Par défaut le style `.tint` suit `.tint(_:)` comme un TabView natif.
    private var selectedStyle: AnyShapeStyle {
        selectedColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint)
    }

    private var unselectedStyle: AnyShapeStyle {
        AnyShapeStyle(unselectedColor ?? Color.primary)
    }

    /// Équivalent de TabSelectionRecognizer: un seul geste pour tap ET drag.
    /// - Tap: la lentille glisse d'un bloc vers l'onglet touché (pas d'étirement, pas de saut).
    /// - Drag: le bord avant colle au doigt, le bord arrière traîne (effet gomme).
    private func dragGesture(itemWidth: CGFloat) -> some Gesture {
        func index(at x: CGFloat) -> CGFloat {
            min(max((x - inset) / itemWidth - 0.5, 0), CGFloat(barItems.count - 1))
        }
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                // La lentille s'agrandit dès l'appui, sans attendre que le doigt bouge.
                // Sauf en quittant la recherche: un simple tap doit changer d'onglet sans transition.
                if !lifted && (selectedIndex != nil || isDragging) { withAnimation(Self.slide) { lifted = true } }
                // Tant que le doigt n'a pas vraiment bougé, les bords restent en place: c'est peut-être un tap.
                if !isDragging {
                    guard abs(value.translation.width) > Self.dragThreshold else { return }
                    isDragging = true
                    headPos = selectedIndex.map { CGFloat($0) } ?? index(at: value.startLocation.x)
                    tailPos = headPos
                    // Le bord avant rejoint le doigt en douceur (une seule fois), puis le suit.
                    withAnimation(Self.slide) { headPos = index(at: value.location.x) }
                    withAnimation(Self.gum) { tailPos = index(at: value.location.x) }
                    return
                }
                let raw = index(at: value.location.x)
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { headPos = raw }
                withAnimation(Self.gum) { tailPos = raw }
            }
            .onEnded { value in
                let target: Int
                if isDragging {
                    target = Int((headPos ?? restPosition).rounded())
                } else {
                    target = Int(index(at: value.location.x).rounded())
                }
                let wasDragging = isDragging
                isDragging = false
                // Depuis la recherche, la lentille n'est nulle part: elle apparaît directement
                // sur l'onglet touché au lieu de glisser depuis le premier.
                if !wasDragging && selectedIndex == nil {
                    var instant = Transaction(); instant.disablesAnimations = true
                    withTransaction(instant) {
                        selection = barItems[target].id
                        headPos = nil
                        tailPos = nil
                        lifted = false
                    }
                    return
                }
                // Un tap (pas un drag) sur l'onglet courant.
                if !wasDragging && barItems[target].id == selection { reselect?(selection) }
                withAnimation(Self.slide) {
                    selection = barItems[target].id
                    headPos = nil
                    lifted = false
                }
                // Après un drag, le bord arrière finit sa course en mou; après un tap, il suit sans traîner.
                // On relit `selection` au lieu de `target`: un binding peut refuser le changement
                // (`.constant`, setter filtrant), et la lentille doit alors revenir sans rester étirée.
                withAnimation(wasDragging ? Self.gum : Self.slide) { tailPos = selectedIndex.map { CGFloat($0) } }
            }
    }
}

/// Appui maintenu: la bulle grossit et s'avance vers la barre, jusqu'à la toucher.
private struct FusionPressStyle: ButtonStyle {
    let side: CGFloat
    let background: GlassTabBarBackground
    /// Faux quand le verre est peint par le fond fusionnant.
    let drawsGlass: Bool
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let size = pressed ? side * 1.3 : side
        // La place réservée ne change pas: la barre ne bouge pas quand la bulle grossit.
        Color.clear
            .frame(width: side, height: side)
            .overlay {
                configuration.label
                    .frame(width: size, height: size)
                    .contentShape(Circle())
                    .modifier(CircleGlass(enabled: drawsGlass, background: background))
                    .offset(x: pressed ? -6 : 0)
            }
            .animation(.spring(duration: 0.3, bounce: 0.35), value: pressed)
            .onChange(of: pressed) { _, new in isPressed = new }
    }
}

private struct CapsuleGlass: ViewModifier {
    let enabled: Bool
    let background: GlassTabBarBackground

    func body(content: Content) -> some View {
        if enabled {
            content.glassSurface(Capsule(), tint: background.tint, clear: background.isClear)
        } else {
            content
        }
    }
}

private struct CircleGlass: ViewModifier {
    let enabled: Bool
    let background: GlassTabBarBackground

    func body(content: Content) -> some View {
        if enabled {
            content.glassSurface(Circle(), tint: background.tint, interactive: true, clear: background.isClear)
        } else {
            content
        }
    }
}

private let previewItems = [
    GlassTabItem(id: 0, title: "Chats", symbol: "bubble.left.and.bubble.right.fill"),
    GlassTabItem(id: 1, title: "Contacts", symbol: "person.2.fill"),
    GlassTabItem(id: 2, title: "Calls", symbol: "phone.fill"),
    GlassTabItem(id: 3, title: "Settings", symbol: "gearshape.fill"),
]

private let customIconItems = [
    GlassTabItem(id: 0, title: "Image", icon: .image(Image(systemName: "star.fill"))),
    GlassTabItem(id: 1, title: "Forme", icon: .custom { RoundedRectangle(cornerRadius: 6).strokeBorder(lineWidth: 2.5) }),
    GlassTabItem(id: 2, title: "Mixte", icon: .custom {
        ZStack {
            Circle().strokeBorder(lineWidth: 2.5)
            Image(systemName: "phone.fill").font(.system(size: 10))
        }
    }),
    GlassTabItem(id: 3, title: "Symbole", symbol: "gearshape.fill"),
]

private struct PreviewBackdrop: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<14, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(hue: Double(i) * 0.09, saturation: 0.75, brightness: 0.9))
                        .frame(height: 96)
                }
            }
            .padding(16)
        }
    }
}

#Preview("GlassTabBar · tint par défaut") {
    struct Demo: View {
        @State var selection = 0
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection).padding(20)
            }
        }
    }
    return Demo()
}

#Preview("GlassTabBar · .tint(.orange)") {
    struct Demo: View {
        @State var selection = 1
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection).padding(20)
            }
            .tint(.orange)
        }
    }
    return Demo()
}

#Preview("GlassTabBar · couleurs explicites") {
    struct Demo: View {
        @State var selection = 2
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection)
                    .glassTabBarColors(selected: .white, unselected: .black.opacity(0.5))
                    .padding(20)
            }
        }
    }
    return Demo()
}

#Preview("GlassTabBar · fallback · sombre · compacte") {
    struct Demo: View {
        @State var selection = 1
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection, compact: true).padding(20)
            }
            .environment(\.glassForceFallback, true)
            .preferredColorScheme(.dark)
        }
    }
    return Demo()
}

#Preview("GlassTabBar · icônes personnalisées") {
    struct Demo: View {
        @State var selection = 1
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: customIconItems, selection: $selection).padding(20)
            }
        }
    }
    return Demo()
}

#Preview("GlassTabBar · fond clear") {
    struct Demo: View {
        @State var selection = 1
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection)
                    .glassTabBarBackground(.clear)
                    .padding(20)
            }
        }
    }
    return Demo()
}

// Sur iOS 18, GlassKit affiche sa barre dessinée: `glassForceFallback` la reproduit ici.
// (L'apparence de la barre SYSTÈME d'iOS 18 demande un simulateur iOS 18.)
#Preview("GlassTabBar · iOS 18 (simulé)") {
    struct Demo: View {
        @State var selection = 0
        var body: some View {
            ZStack(alignment: .bottom) {
                PreviewBackdrop()
                GlassTabBar(items: previewItems, selection: $selection).padding(20)
            }
            .environment(\.glassForceFallback, true)
        }
    }
    return Demo()
}

#Preview("iOS 26+ natif / iOS 18 simulé") {
    struct Demo: View {
        @State var selection = 0
        var body: some View {
            ZStack {
                PreviewBackdrop()
                VStack(spacing: 40) {
                    Text("iOS 26+ (natif)").font(.headline)
                    GlassTabBar(items: previewItems, selection: $selection)
                    Text("iOS 18 (GlassKit)").font(.headline)
                    GlassTabBar(items: previewItems, selection: $selection)
                        .environment(\.glassForceFallback, true)
                }
                .padding(20)
            }
        }
    }
    return Demo()
}
