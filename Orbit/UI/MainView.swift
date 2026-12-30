import SwiftUI

struct MainView: View {
    private static let center = CGPoint(x: 190, y: 232)

    let model: OrbitModel

    @State private var opensAtLogin = LoginItem.isOn
    @State private var isOverCenter = false

    var body: some View {
        ZStack(alignment: .top) {
            if isGrid { grid } else { ring }
            HeaderView(title: isGrid ? "Orbit" : nil, icon: nil, back: nil) {
                if isGrid { findButton.controlSize(.large) }
                options
            }
        }
    }

    private var isGrid: Bool { model.moons.count > OrbitRing.capacity }

    private var ring: some View {
        let count = model.moons.count
        return ZStack {
            Circle()
                .stroke(Color.orbitRingLine, lineWidth: 1)
                .frame(width: OrbitRing.radius(for: count) * 2, height: OrbitRing.radius(for: count) * 2)
                .position(Self.center)
            OrbitRing {
                ForEach(model.moons) { moon in
                    MoonItem(
                        moon: moon, iconSize: OrbitRing.iconSize(for: count),
                        spacing: count <= 8 ? 5 : 2, font: count <= 8 ? .body : .callout
                    )
                    .frame(width: nameWidth)
                }
            }
            .frame(width: Self.center.x * 2, height: Self.center.y * 2)
            .position(Self.center)
            centerButton.position(Self.center)
            if count == 0 {
                VStack(spacing: 3) {
                    Text("No moons yet").font(.title3.bold())
                    Text("Each one adds a small tool to your Mac.").foregroundStyle(Color.orbitSecondary)
                }
                .position(x: Self.center.x, y: 392)
            }
        }
    }

    // At 8 and 12 moons two neighbors sit almost one above the other, so long names get less room.
    private var nameWidth: CGFloat {
        switch model.moons.count {
        case 8, 12: 60
        case ...7: 86
        default: 72
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(86), spacing: 2), count: 4), spacing: 0) {
                ForEach(model.moons) { moon in
                    MoonItem(moon: moon, iconSize: 56, spacing: 5, font: .body)
                        .frame(height: 97, alignment: .top)
                }
            }
            .padding(.top, 58 - HeaderView<EmptyView>.height)
        }
        .clipped()
        .padding(.top, HeaderView<EmptyView>.height)
    }

    private var centerButton: some View {
        Button(action: model.openFind) {
            VStack(spacing: 7) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 20, height: 20)
                Text("Find\nMoons")
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.orbitCenterLabel)
            .frame(width: 104, height: 104)
            .background(isOverCenter ? Color.orbitCenterHover : .orbitCenter, in: .circle)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onContinuousHover { phase in
            isOverCenter = if case .active(let point) = phase { hypot(point.x - 52, point.y - 52) <= 52 } else { false }
        }
        .onDisappear { isOverCenter = false }
        .overlay {
            if model.hasNews {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 12, height: 12)
                    .padding(3)
                    .background(Color.orbitWindow, in: .circle)
                    .offset(x: 52 * cos(.pi / 4), y: -52 * sin(.pi / 4))
                    .allowsHitTesting(false)
            }
        }
    }

    private var findButton: some View {
        Button(action: model.openFind) {
            HStack(spacing: 7) {
                Text("Find Moons")
                if model.hasNews {
                    Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                }
            }
        }
        .buttonHover()
    }

    private var options: some View {
        MoreMenu {
            Toggle("Open at Login", isOn: Binding(get: { opensAtLogin }, set: { _ in
                LoginItem.toggle()
                opensAtLogin = LoginItem.isOn
            }))
            Divider()
            Button("About Orbit", action: AppDelegate.showAbout)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            opensAtLogin = LoginItem.isOn
        }
    }
}
