import SwiftUI
import GlassKit

/// ÉTAPE 5 — La tab bar de Telegram, assemblée avec tout ce qui précède:
/// GlassSurface (étape 1), teinte (2), GlassGroup (3), ressort (4).
/// Drag sur la barre: la lentille suit le doigt, grossit, puis se cale.
struct Step5TabBar: View {
    @State private var selection = 0
    @State private var compact = false
    enum Fond: String, CaseIterable {
        case regular, clear, couleur
        func background(_ color: Color) -> GlassTabBarBackground {
            switch self {
            case .regular: .regular
            case .clear: .clear
            case .couleur: .tinted(color.opacity(0.45))
            }
        }
    }
    @State private var barFond: Fond = .regular
    @State private var searchFond: Fond = .regular
    @State private var native = true
    @State private var lens = true
    enum Palette: String, CaseIterable { case system, orange, custom }
    @State private var palette: Palette = .system

    private let items = [
        GlassTabItem(id: 0, title: "Chats", symbol: "bubble.left.and.bubble.right.fill"),
        GlassTabItem(id: 1, title: "Contacts", symbol: "person.2.fill"),
        GlassTabItem(id: 2, title: "Calls", icon: .custom {
            // Icône personnalisée: une vue SwiftUI, qui prend la couleur de l'onglet.
            ZStack {
                Circle().strokeBorder(lineWidth: 2.5)
                Image(systemName: "phone.fill").font(.system(size: 10))
            }
        }),
        GlassTabItem(id: 3, title: "Settings", symbol: "gearshape.fill"),
        GlassTabItem(id: 4, title: "Search", symbol: "magnifyingglass", role: .search),
    ]

    var body: some View {
        StepScaffold(
            title: "5 · Tab bar",
            note: "Tape un onglet ou fais glisser ton doigt sur la barre. Onglet actif: \(items[selection].title).",
            stage: {
                // Comme une vraie app: du contenu défile SOUS la barre. Le glass n'est
                // visible que s'il y a du contraste derrière lui.
                ZStack(alignment: .bottom) {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(0..<14, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(LinearGradient(
                                        colors: [Color(hue: Double(i) * 0.09, saturation: 0.75, brightness: 0.95),
                                                 Color(hue: Double(i) * 0.09 + 0.08, saturation: 0.8, brightness: 0.75)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(height: 96)
                                    .overlay(Text("Chat \(i + 1)").font(.title3.bold()).foregroundStyle(.white))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 110)
                    }
                    // La barre se replie en bulle quand on descend.
                    .glassTabBarMinimizeOnScroll()
                    GlassTabBar(items: items, selection: $selection, compact: compact)
                        // Comme un TabView natif: `.tint` colore l'onglet sélectionné.
                        .glassTabBarStyle(native ? .automatic : .custom)
                        .glassTabBarLens(lens)
                        .glassTabBarBackground(barFond.background(.blue),
                                               search: searchFond.background(.orange))
                        .tint(palette == .orange ? .orange : nil)
                        // Couleurs explicites (sélectionné / non sélectionné).
                        .glassTabBarColors(
                            selected: palette == .custom ? .pink : nil,
                            unselected: palette == .custom ? .black.opacity(0.45) : nil)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                }
            },
            controls: {
                Toggle("Loupe sous le doigt (iOS < 26)", isOn: $lens)
                Toggle("Barre native (iOS 26+)", isOn: $native)
                Toggle("Compacte (icônes seules)", isOn: $compact)
                LabeledContent("Fond barre") { fondPicker($barFond) }
                LabeledContent("Fond recherche") { fondPicker($searchFond) }
                Picker("Couleurs", selection: $palette) {
                    ForEach(Palette.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            })
    }

    private func fondPicker(_ selection: Binding<Fond>) -> some View {
        Picker("Fond", selection: selection) {
            ForEach(Fond.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

#Preview("Step5TabBar") {
    NavigationStack { Step5TabBar() }
}
