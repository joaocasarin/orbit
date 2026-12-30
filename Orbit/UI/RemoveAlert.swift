import SwiftUI

extension View {
    func removeAlert(for moon: Binding<Moon?>, model: OrbitModel) -> some View {
        modifier(RemoveAlert(moon: moon, model: model))
    }
}

private struct RemoveAlert: ViewModifier {
    @Binding var moon: Moon?
    let model: OrbitModel

    @State private var deletesData = false

    func body(content: Content) -> some View {
        content
            .alert(
                "Remove \(moon?.name ?? "")?",
                isPresented: Binding(get: { moon != nil }, set: { if !$0 { moon = nil } }),
                presenting: moon
            ) { moon in
                Button("Remove", role: .destructive) { model.remove(moon.id, deletingData: deletesData) }
                Button("Cancel", role: .cancel) {}
                    .keyboardShortcut(.defaultAction)
            } message: { _ in
                Text("You can download it again later.")
            }
            .dialogSuppressionToggle("Also delete its settings and data", isSuppressed: $deletesData)
            .onChange(of: moon?.id) { _, id in
                if id != nil { deletesData = false }
            }
    }
}
