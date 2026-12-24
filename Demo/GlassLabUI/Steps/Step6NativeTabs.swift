import SwiftUI
import GlassKit

/// ÉTAPE 6 — `GlassTabView`: la barre système sur iOS 26+, ou celle de GlassKit.
/// "Comme une vraie app": `GlassTabView` à la racine (plein écran), une `NavigationStack`
/// dans chaque onglet, et un push vers un détail.
struct Step6NativeTabs: View {
    @State private var style: GlassTabBarStyle = .automatic
    @State private var showApp = false

    var body: some View {
        VStack(spacing: 16) {
            Picker("Barre", selection: $style) {
                Text("automatic").tag(GlassTabBarStyle.automatic)
                Text("custom").tag(GlassTabBarStyle.custom)
            }
            .pickerStyle(.segmented)
            Text("automatic = barre système sur iOS 26+, GlassKit avant.\ncustom = toujours GlassKit.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Ouvrir l'app en plein écran") { showApp = true }
                .buttonStyle(.borderedProminent)
            Spacer()
        }
        .padding(16)
        .navigationTitle("6 · TabView natif")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showApp) {
            DemoApp(style: style) { showApp = false }
        }
    }
}

private struct DemoApp: View {
    let style: GlassTabBarStyle
    let close: () -> Void
    @State private var tab = 0

    private let items = [
        GlassTabItem(id: 0, title: "Chats", symbol: "bubble.left.and.bubble.right.fill"),
        GlassTabItem(id: 1, title: "Contacts", symbol: "person.2.fill"),
        GlassTabItem(id: 2, title: "Calls", icon: .custom {
            ZStack {
                Circle().strokeBorder(lineWidth: 2.5)
                Image(systemName: "phone.fill").font(.system(size: 10))
            }
        }),
        GlassTabItem(id: 3, title: "Settings", symbol: "gearshape.fill"),
        GlassTabItem(id: 4, title: "Search", symbol: "magnifyingglass", role: .search),
    ]

    var body: some View {
        GlassTabView(items: items, selection: $tab) { id in
            NavigationStack {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(0..<12, id: \.self) { i in
                            NavigationLink {
                                Text("Détail \(items[id].title) · \(i + 1)").font(.title)
                                    .navigationTitle("Détail")
                            } label: {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(Color(hue: Double(i + id * 3) * 0.09, saturation: 0.7, brightness: 0.9))
                                    .frame(height: 90)
                                    .overlay(Text("\(items[id].title) · \(i + 1)")
                                        .font(.headline).foregroundStyle(.white))
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 80)
                }
                .glassTabBarMinimizeOnScroll()
                // Un inset DANS l'onglet: il doit rester au-dessus de la barre d'onglets.
                .safeAreaInset(edge: .bottom) {
                    Text("safeAreaInset de l'onglet")
                        .font(.footnote.bold()).padding(10)
                        .frame(maxWidth: .infinity).background(.yellow)
                }
                .navigationTitle(items[id].title)
                .modifier(SearchField(active: items[id].role == .search))
                .toolbar {
                    if id == 0 { ToolbarItem(placement: .topBarTrailing) { Button("Fermer", action: close) } }
                }
            }
        }
        .glassTabBarStyle(style)
    }
}

#Preview("Step6NativeTabs") {
    NavigationStack { Step6NativeTabs() }
}

/// Le champ de recherche, seulement sur l'onglet de rôle `.search`.
private struct SearchField: ViewModifier {
    let active: Bool
    @State private var query = ""

    func body(content: Content) -> some View {
        if active {
            content.searchable(text: $query,
                               placement: .navigationBarDrawer(displayMode: .always),
                               prompt: "Rechercher")
        } else {
            content
        }
    }
}
