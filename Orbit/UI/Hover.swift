import SwiftUI

extension View {
    func softHover() -> some View { modifier(SoftHover()) }

    func buttonHover(isProminent: Bool = false) -> some View { modifier(ButtonHover(isProminent: isProminent)) }

    func handPointer(_ isHovering: Binding<Bool>) -> some View {
        pointerStyle(.link).onHover { isHovering.wrappedValue = $0 }
    }
}

private struct SoftHover: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background(isHovering ? Color.orbitHover : .clear, in: .rect(cornerRadius: 7))
            .handPointer($isHovering)
    }
}

private struct ButtonHover: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlSize) private var controlSize
    @State private var isHovering = false

    let isProminent: Bool

    private var tint: Color {
        colorScheme == .dark && !isProminent ? .white.opacity(0.06) : .black.opacity(0.08)
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                Color.clear
                    .background(isHovering ? tint : .clear, in: .buttonBorder)
                    .allowsHitTesting(false)
            }
            .buttonBorderShape(controlSize == .large ? .automatic : .roundedRectangle(radius: 6))
            .handPointer($isHovering)
    }
}
