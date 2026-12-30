import SwiftUI

struct MessageView<Icon: View>: View {
    let icon: Icon
    let title: String
    let text, button: String?
    let isProminent: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            icon.padding(.bottom, 16)
            Text(title).font(.title3.bold())
            if let text {
                Text(text)
                    .foregroundStyle(Color.orbitSecondary)
                    .frame(maxWidth: 250)
                    .padding(.top, 6)
            }
            if let button {
                Group {
                    if isProminent {
                        Button(button, action: action).buttonStyle(.borderedProminent)
                    } else {
                        Button(button, action: action)
                    }
                }
                .buttonHover(isProminent: isProminent)
                .controlSize(.large)
                .padding(.top, 16)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
