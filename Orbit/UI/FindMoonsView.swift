import SwiftUI

struct FindMoonsView: View {
    @Environment(\.colorScheme) private var colorScheme

    let model: OrbitModel

    var body: some View {
        switch model.catalog {
        case .loaded(let catalog) where catalog.moons.isEmpty:
            message("moon", "No moons yet", "Try again later. The ones you have still work.")
        case .loaded(let catalog):
            list(catalog.moons)
        case .none, .loading:
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Looking for moons…").font(.title3.bold())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .offline:
            message("wifi.slash", "You’re offline", "Connect to the internet to find moons. The ones you have still work.")
        case .failed:
            message("exclamationmark.triangle", "Couldn’t load moons", "Try again in a few minutes. The ones you have still work.")
        }
    }

    private func list(_ moons: [CatalogMoon]) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(moons) { moon in
                    CatalogRowView(moon: moon)
                        .overlay(alignment: .bottom) {
                            if moon.id != moons.last?.id {
                                Color.orbitSeparator
                                    .frame(height: 1)
                                    .padding(.leading, 56)
                            }
                        }
                }
            }
            .background(Color.orbitGroup)
            .clipShape(.rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(colorScheme == .light ? Color.orbitSeparator : .clear))
            .padding([.horizontal, .bottom], 12)
        }
        .clipped()
        .padding(.top, HeaderView<EmptyView>.height)
    }

    private func message(_ symbol: String, _ title: String, _ text: String) -> some View {
        let icon = Image(systemName: symbol)
            .font(.system(size: 36, weight: .medium))
            .foregroundStyle(Color.orbitSecondary)
        return MessageView(icon: icon, title: title, text: text, button: "Try Again", isProminent: false) {
            Task { await model.look(quietly: false) }
        }
    }
}
