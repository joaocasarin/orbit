import SwiftUI

struct HeaderView<Trailing: View>: View {
    static var height: CGFloat { NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height }

    private let title: String?
    private let icon: NSImage?
    private let back: (() -> Void)?
    private let trailing: Trailing

    init(title: String?, icon: NSImage?, back: (() -> Void)?, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.icon = icon
        self.back = back
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            if let back {
                Button(action: back) {
                    Label("Back", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                        .font(.title3.bold())
                        .frame(width: 28, height: 28)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .softHover()
                .padding(.trailing, -2)
            }
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            }
            if let title {
                Text(title)
                    .font(.title3.bold())
                    .lineLimit(1)
                    .help(title)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, back == nil ? 84 : 80)
        .padding(.trailing, 10)
        .frame(height: Self.height)
    }
}

struct MoreMenu<Items: View>: View {
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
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
        .softHover()
    }
}
