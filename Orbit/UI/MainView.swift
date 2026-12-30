import SwiftUI

struct MainView: View {
    let model: OrbitModel

    @State private var opensAtLogin = LoginItem.isOn

    var body: some View {
        HeaderView(title: nil, icon: nil, back: nil) { options }
    }

    private var options: some View {
        Menu {
            Toggle("Open at Login", isOn: Binding(get: { opensAtLogin }, set: { _ in
                LoginItem.toggle()
                opensAtLogin = LoginItem.isOn
            }))
            Divider()
            Button("About Orbit", action: AppDelegate.showAbout)
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .foregroundStyle(Color.orbitSecondary)
                .frame(width: 28, height: 28)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            opensAtLogin = LoginItem.isOn
        }
    }
}
