import SwiftUI

struct NoticeView: View {
    @Environment(\.colorScheme) private var colorScheme

    let notice: Notice
    let model: OrbitModel

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            Text(notice.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                switch notice {
                case .ready, .severalReady:
                    Button("Later", action: model.dismissNotice).buttonHover()
                    Button("Reopen Now", action: model.reopen).buttonStyle(.borderedProminent)
                        .buttonHover(isProminent: true)
                case .turnedOff, .allTurnedOff:
                    Button("OK", action: model.dismissNotice).buttonHover()
                }
            }
        }
        .padding(12)
        .background(Color.orbitGroup, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(colorScheme == .light ? Color.orbitSeparator : .clear))
        .padding([.horizontal, .bottom], 12)
    }
}
