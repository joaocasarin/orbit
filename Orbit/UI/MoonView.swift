import SwiftUI

struct MoonView: View {
    let model: OrbitModel
    let moon: Moon
    let back: () -> Void

    @State private var removing: Moon?

    var body: some View {
        ZStack(alignment: .top) {
            content
            HeaderView(title: moon.name, icon: moon.icon, back: back) {
                MoreMenu {
                    if moon.state == .on {
                        Button("Turn Off") { model.turnOff(moon.id) }
                        Divider()
                    }
                    Button("Remove…", role: .destructive) { removing = moon }
                }
            }
        }
        .removeAlert(for: $removing, model: model)
    }

    @ViewBuilder private var content: some View {
        switch moon.state {
        case .on:
            if let controller = model.viewController(for: moon.id) { screen(controller) }
        case .off:
            message("\(moon.name) is off", "Your settings are saved.", "Turn On") { model.turnOn(moon.id) }
        case .waitsForReopening:
            message("\(moon.name) is almost ready", "Reopen Orbit to load it.", "Reopen Now", action: model.reopen)
        case .needsNewVersion:
            message(
                "\(moon.name) needs a new version", "This one doesn’t work with this Orbit.", "Find Moons",
                action: model.openFind
            )
        }
    }

    private func screen(_ controller: NSViewController) -> some View {
        GeometryReader { area in
            ScrollView([.horizontal, .vertical]) {
                MoonController(controller: controller)
                    .id(ObjectIdentifier(controller))
                    .frame(
                        width: max(area.size.width, moon.screenSize.width),
                        height: max(area.size.height, moon.screenSize.height)
                    )
            }
            .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
        }
        .clipped()
        .padding(.top, HeaderView<EmptyView>.height)
    }

    private func message(
        _ title: String, _ text: String, _ button: String, action: @escaping () -> Void
    ) -> some View {
        let icon = Image(nsImage: moon.icon)
            .resizable()
            .scaledToFit()
            .frame(width: 72, height: 72)
            .saturation(0)
            .opacity(0.42)
        return MessageView(icon: icon, title: title, text: text, button: button, isProminent: true, action: action)
    }
}

private struct MoonController: NSViewControllerRepresentable {
    let controller: NSViewController

    func makeNSViewController(context: Context) -> NSViewController { controller }

    func updateNSViewController(_ controller: NSViewController, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}
