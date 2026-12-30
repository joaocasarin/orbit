import SwiftUI

extension RowState {
    var extraLine: String? {
        switch self {
        case .readyAfterReopening: "Ready after reopening"
        case .requiresOrbit(let orbit, let version?): "\(version) requires Orbit \(orbit)"
        case .requiresOrbit(let orbit, nil): "Requires Orbit \(orbit)"
        case .failed: "Download failed"
        case .available, .downloading, .installed, .newVersion: nil
        }
    }

    var buttonTitle: String? {
        switch self {
        case .available: "Download"
        case .newVersion(let version): "Download \(version)"
        case .requiresOrbit: "Get Orbit"
        case .failed: "Try Again"
        case .downloading, .installed, .readyAfterReopening: nil
        }
    }
}

struct CatalogRowView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(\.openURL) private var openURL

    @State private var isOverSource = false

    private let moon: CatalogMoon
    private let icon: NSImage

    init(moon: CatalogMoon) {
        self.moon = moon
        icon = NSImage(data: moon.icon) ?? Moon.missingIcon
    }

    var body: some View {
        let state = model.rowState(moon)
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(moon.name)
                        .fontWeight(.semibold)
                        .help(moon.name)
                    sourceButton
                    Text(model.rowVersion(moon).description)
                        .font(.subheadline)
                        .foregroundStyle(Color.orbitSecondary)
                        .layoutPriority(1)
                }
                .zIndex(1)
                Text(moon.summary)
                    .font(.callout)
                    .foregroundStyle(Color.orbitSecondary)
                    .help(moon.summary)
                if case .downloading(let progress) = state {
                    ProgressView(value: progress)
                        .padding(.top, 3)
                } else if let line = state.extraLine {
                    Text(line)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(state == .failed ? Color.orbitError : Color.primary)
                        .help(line)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing(state)
                .fixedSize()
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(height: isTall(state) ? 70 : 52)
    }

    private var sourceButton: some View {
        Button {
            openURL(moon.repository)
        } label: {
            Label("View source on GitHub", systemImage: "arrow.up.right")
                .labelStyle(.iconOnly)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isOverSource ? Color.primary : .orbitSecondary)
                .frame(width: 22, height: 22)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .softHover()
        .onHover { isOverSource = $0 }
        .help("View source on GitHub")
        .padding(.vertical, -5)
        .padding(.leading, 1)
        .padding(.trailing, 2)
    }

    private func isTall(_ state: RowState) -> Bool {
        if case .downloading = state { true } else { state.extraLine != nil }
    }

    @ViewBuilder private func trailing(_ state: RowState) -> some View {
        if case .downloading(let progress) = state {
            Text("\(Int(progress * 100))%")
                .monospacedDigit()
                .foregroundStyle(Color.orbitSecondary)
                .frame(minWidth: 34, alignment: .trailing)
        } else if state == .installed {
            Text("Installed").foregroundStyle(Color.orbitSecondary)
        } else if let title = state.buttonTitle {
            Button(title) {
                if case .requiresOrbit = state {
                    openURL(URL(string: "https://github.com/joaocasarin/orbit/releases/latest")!)
                } else {
                    Task { await model.download(moon.id) }
                }
            }
            .buttonHover()
        }
    }
}
