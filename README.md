# GlassKit

Surface de verre et tab bar "liquid glass" en SwiftUI pur, avec un repli dessiné avant iOS 26.

- iOS 26+: `.glassEffect` natif.
- iOS 17 à 25: faux verre dessiné (flou, teinte, reflet, bord lumineux, ombre).
- Sans API privée.

## Installation (Swift Package Manager)

```swift
.package(url: "https://github.com/LACHKAR99ZAKARIA/GlassKit.git", from: "1.0.6")
```

Puis `import GlassKit`.

## Utilisation

```swift
// Surface de verre
Text("Hello")
    .padding(24)
    .glassSurface(Capsule(), tint: .panel, interactive: true)

// Fusion de formes proches (natif iOS 26)
GlassGroup(spacing: 40) {
    HStack(spacing: 10) {
        Color.clear.frame(width: 90, height: 90).glassSurface(Circle(), tint: .untinted, clear: true)
        Color.clear.frame(width: 170, height: 90).glassSurface(Capsule(), tint: .untinted, clear: true)
    }
}

// Tab bar
GlassTabBar(items: items, selection: $selection)
    .tint(.orange)                                              // onglet sélectionné, comme un TabView
    .glassTabBarColors(selected: .pink, unselected: .gray)      // ou couleurs explicites
```

### Barre système ou barre GlassKit

`GlassTabView` est un conteneur (contenu + barre). Sur iOS 26+ il utilise le vrai `TabView` système (lentille native, minimisation au scroll, sidebar iPad); avant iOS 26, ou en `.custom`, il affiche `GlassTabBar`.

```swift
GlassTabView(items: items, selection: $tab) { id in
    switch id { case 0: Chats(); default: Settings() }
}
.glassTabBarStyle(.automatic)   // .automatic / .native: système sur iOS 26+, sinon GlassKit
                                // .custom: toujours GlassKit
```

**Navigation:** mets la `NavigationStack` DANS chaque onglet (dans la closure de contenu), pas autour du `GlassTabView`. Sinon un push recouvre tout l'écran, barre comprise (c'est le même comportement qu'un `TabView` système).

**`GlassTabBar` seule:** sur iOS 26+ elle affiche aussi la barre du système (`UITabBar`). Pour notre barre (lentille chewing-gum, `glassTabBarBackground`), ajoute `.glassTabBarStyle(.custom)`. En natif, `.tint` et `glassTabBarColors` s'appliquent; le fond et la lentille sont ceux du système.

**iPad:** la barre GlassKit est centrée, ajustée aux onglets et affiche les titres seuls; dans `GlassTabView` elle est en haut, comme la barre système.

**`safeAreaInset` / `safeAreaBar`:** ceux du contenu d'un onglet s'empilent au-dessus de la barre. Pour cela, en barre GlassKit, le contenu est hébergé dans un `UIHostingController`: ses *preferences* (par ex. `.preferredColorScheme`, un titre destiné à une `NavigationStack` extérieure) ne remontent pas hors du `GlassTabView`.

En natif: `.tint(_:)` colore l'onglet sélectionné; `glassTabBarColors` et `compact` ne s'appliquent pas (le système décide); une icône `.custom { vue }` est figée en image (elle suit la couleur de l'onglet). `glassForceFallback` force la barre GlassKit.

### Icônes des onglets

Chaque onglet accepte un SF Symbol, une image d'assets, une `Image` ou n'importe quelle vue. L'icône prend la couleur de l'onglet (sélectionné ou non), comme un SF Symbol.

```swift
let items = [
    GlassTabItem(id: 0, title: "Chats", symbol: "bubble.left.fill"),                  // SF Symbol
    GlassTabItem(id: 1, title: "Logo", assetName: "logo", bundle: nil),               // catalogue d'assets
    GlassTabItem(id: 2, title: "Photo", icon: .image(Image("photo"))),                // Image SwiftUI
    GlassTabItem(id: 3, title: "Forme", icon: .custom {                               // vue dessinée
        Circle().strokeBorder(lineWidth: 2.5)
    }),
]
```

Les images sont rendues en mode `template` (une seule couleur) dans une zone de 24 × 24 pt (22 en mode compact).

### Fond de la barre: givré ou clair

```swift
GlassTabBar(items: items, selection: $tab)
    .glassTabBarBackground(.tinted(.blue.opacity(0.4)),      // ou .regular (défaut, givré), .clear
                           search: .tinted(.orange.opacity(0.4)))  // bulle recherche à part (facultatif)
```

`.clear` laisse passer presque tout ce qui défile derrière (plus de réfraction, moins de lisibilité). Sans effet sur la barre système de `GlassTabView` (le système décide).

### Onglet de recherche

```swift
GlassTabItem(id: 4, title: "Search", symbol: "magnifyingglass", role: .search)
```

Il s'affiche dans sa propre bulle à droite de la barre (sur la barre GlassKit iOS 26+, un appui maintenu la fait fusionner avec la barre) (en natif: `Tab(role: .search)` sur iOS 26, `.prominent` sur iOS 27 pour garder la bulle séparée). Mets `.searchable` sur le contenu de cet onglet, dans sa `NavigationStack`, avec `placement: .navigationBarDrawer(displayMode: .always)` pour que le champ soit toujours visible.

### Toucher l'onglet courant

Comme avec la barre système, toucher l'onglet déjà sélectionné ramène sa `NavigationStack` à la racine. C'est automatique dans un `GlassTabView`. Avec un `GlassTabBar` seul, fais-le toi-même:

```swift
GlassTabBar(items: items, selection: $tab)
    .onGlassTabReselect { _ in path = NavigationPath() }
```

### Replier la barre au défilement

```swift
ScrollView { … }
    .glassTabBarMinimizeOnScroll()
```

En descendant, la barre se replie en une bulle avec l'onglet courant (dans l'onglet recherche : le dernier visité, à côté de la loupe); elle revient en remontant, en haut de liste ou au tap. iPhone seulement. Dans un `GlassTabView` natif, c'est le repli du système (`tabBarMinimizeBehavior`).

### Verre réfractant avant iOS 26

Sur iOS 17 et 18, le verre déforme le contenu qui passe derrière lui, comme le fait Telegram. Cela repose sur des **API privées** de Core Animation (`CABackdropLayer`, `CAFilter`, `CAMutableMeshTransform`): Apple peut refuser l'app à la review, et une mise à jour peut les changer. Pour rester sur des API publiques (flou simple):

```swift
ContentView().glassRefraction(false)
```

Le flou simple est aussi utilisé avec « Réduire la transparence ». Les formes fusionnées d'un `GlassGroup` sont floutées, sans réfraction.

### Fusion de formes (`GlassGroup`)

Sur iOS 26+, `GlassEffectContainer` fusionne les formes proches. Avant, GlassKit dessine la même fusion (un seul verre découpé par l'union "liquide" des formes), sans réfraction. La fusion dessinée suit les changements de position (drag, slider) mais n'interpole pas une animation `withAnimation`.

### Couleurs de la tab bar

| Besoin | API |
|---|---|
| Couleur de l'onglet sélectionné, comme un `TabView` natif | `.tint(_:)` sur la barre ou un parent (défaut: le `tint` de l'environnement) |
| Couleurs explicites | `.glassTabBarColors(selected:unselected:)` |
| Couper la loupe sous le doigt (avant iOS 26) | `.glassTabBarLens(false)` |
| Teinte du verre | `glassSurface(_, tint: .panel / .untinted / .clear / .custom(Color))` |

### Tester le repli sur un simulateur récent

```swift
view.environment(\.glassForceFallback, true)
```

## Contenu

| Type | Rôle |
|---|---|
| `glassSurface(_:tint:interactive:clear:)` | verre natif ou dessiné selon l'OS |
| `GlassGroup` | `GlassEffectContainer` en natif, fusion dessinée avant |
| `GlassTint` | `.panel`, `.untinted`, `.clear`, `.custom(Color)` |
| `Animation.glass` | ressort adapté à l'OS (`GlassSpring.legacy` / `.ios26`) |
| `GlassTabBar` | barre avec une lentille en "chewing-gum" qui suit le doigt |
| `GlassTabView` | conteneur: barre système sur iOS 26+, GlassKit sinon (`.glassTabBarStyle`) |
| `GlassTabItem`, `GlassTabIcon` | onglet; icône = `.symbol`, `.asset`, `.image` ou `.custom { ... }` |
| `GlassImpl` | quelle implémentation est active (`resolve`, `mergesShapes`) |

## Limites

- Pas de réfraction dans le repli (elle demande des API privées).
- Pas de réglage du rayon de flou natif ni de la luminosité adaptative.
- Seule la variante iOS 27 a été testée sur simulateur; le repli se teste avec `glassForceFallback`.

## Pièges de la tab bar

- Dans un `GlassEffectContainer`, le verre fusionne les formes qui se chevauchent: la lentille est donc un verre indépendant.
- Le natif suit mal un `scaleEffect` sur du verre: on change la vraie taille (`frame`).
- Le verre réfracte ce qui est dessous: les libellés sous la lentille sont masqués, la lentille affiche sa propre copie nette.

## Démo

`Demo/GlassLabUI.xcodeproj` utilise le package en local (6 étapes: OS, teintes, fusion, ressorts, tab bar, TabView).
