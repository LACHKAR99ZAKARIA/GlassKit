# GlassKit

Surface de verre et tab bar "liquid glass" en SwiftUI pur, avec un repli dessiné avant iOS 26.

- iOS 26+: `.glassEffect` natif.
- iOS 17 à 25: faux verre dessiné (flou, teinte, reflet, bord lumineux, ombre).
- Sans API privée.

## Installation (Swift Package Manager)

```swift
.package(url: "https://github.com/LACHKAR99ZAKARIA/GlassKit.git", from: "1.0.0")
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

### Couleurs de la tab bar

| Besoin | API |
|---|---|
| Couleur de l'onglet sélectionné, comme un `TabView` natif | `.tint(_:)` sur la barre ou un parent (défaut: le `tint` de l'environnement) |
| Couleurs explicites | `.glassTabBarColors(selected:unselected:)` |
| Teinte du verre | `glassSurface(_, tint: .panel / .untinted / .clear / .custom(Color))` |

### Tester le repli sur un simulateur récent

```swift
view.environment(\.glassForceFallback, true)
```

## Contenu

| Type | Rôle |
|---|---|
| `glassSurface(_:tint:interactive:clear:)` | verre natif ou dessiné selon l'OS |
| `GlassGroup` | `GlassEffectContainer` en natif, passe-plat avant |
| `GlassTint` | `.panel`, `.untinted`, `.clear`, `.custom(Color)` |
| `Animation.glass` | ressort adapté à l'OS (`GlassSpring.legacy` / `.ios26`) |
| `GlassTabBar` | barre avec une lentille en "chewing-gum" qui suit le doigt |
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

`Demo/GlassLabUI.xcodeproj` utilise le package en local (5 étapes: OS, teintes, fusion, ressorts, tab bar).
