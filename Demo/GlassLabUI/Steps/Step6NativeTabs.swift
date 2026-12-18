import SwiftUI
import GlassKit

/// ÉTAPE 6 — `GlassTabView`: la barre système sur iOS 26+, ou celle de GlassKit.
struct Step6NativeTabs: View {
    @State private var tab = 0
    @State private var style: GlassTabBarStyle = .automatic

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
    ]

    var body: some View {
        VStack(spacing: 0) {
            Picker("Barre", selection: $style) {
                Text("automatic (système iOS 26+)").tag(GlassTabBarStyle.automatic)
                Text("custom (GlassKit)").tag(GlassTabBarStyle.custom)
            }
            .pickerStyle(.segmented)
            .padding(12)

            GlassTabView(items: items, selection: $tab) { id in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(0..<12, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color(hue: Double(i + id * 3) * 0.09, saturation: 0.7, brightness: 0.9))
                                .frame(height: 90)
                                .overlay(Text("\(items[id].title) · \(i + 1)")
                                    .font(.headline).foregroundStyle(.white))
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 80)
                }
            }
            .glassTabBarStyle(style)
        }
        .navigationTitle("6 · TabView natif")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Step6NativeTabs") {
    NavigationStack { Step6NativeTabs() }
}
