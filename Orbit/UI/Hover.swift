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
    @State private var isHovering = false

    let isProminent: Bool

    func body(content: Content) -> some View {
        content
            .brightness(isHovering ? (colorScheme == .dark && !isProminent ? 0.07 : -0.07) : 0)
            .handPointer($isHovering)
    }
}
