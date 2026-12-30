import SwiftUI

struct MessageView: View {
    let icon: Image?
    let title: String
    let text, button: String?
    let isProminent: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let icon {
                icon
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(Color.orbitSecondary)
                    .padding(.bottom, 16)
            }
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
