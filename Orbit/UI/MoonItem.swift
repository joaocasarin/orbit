import SwiftUI

struct MoonItem: View {
    @Environment(OrbitModel.self) private var model

    private let moon: Moon
    private let iconSize, spacing: CGFloat
    private let font: Font

    @State private var removing: Moon?
    @State private var isHovering = false

    init(moon: Moon, iconSize: CGFloat, spacing: CGFloat, font: Font) {
        self.moon = moon
        self.iconSize = iconSize
        self.spacing = spacing
        self.font = font
    }

    var body: some View {
        Button {
            model.screen = .moon(moon.id)
        } label: {
            VStack(spacing: spacing) {
                Image(nsImage: moon.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .saturation(isOn ? 1 : 0)
                    .colorMultiply(isHovering ? Color(white: isOn ? 0.84 : 0.6) : .white)
                    .opacity(isOn ? 1 : 0.42)
                    .background(Color.orbitWindow.padding(-2))
                VStack(spacing: 0) {
                    Text(moon.name)
                        .font(font.weight(.medium))
                        .lineLimit(1)
                    if !isOn {
                        Text("Off").font(.subheadline)
                    }
                }
                .foregroundStyle(isOn ? Color.primary : Color.orbitSecondary)
                .background(Color.orbitWindow.padding(-2))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .handPointer($isHovering)
        .help(moon.name)
        .contextMenu {
            switch moon.state {
            case .on:
                Button("Turn Off") { model.turnOff(moon.id) }
                Divider()
            case .off:
                Button("Turn On") { model.turnOn(moon.id) }
                Divider()
            case .waitsForReopening, .needsNewVersion: EmptyView()
            }
            Button("Remove…", role: .destructive) { removing = moon }
        }
        .removeAlert(for: $removing, model: model)
    }

    private var isOn: Bool { moon.state == .on }
}
