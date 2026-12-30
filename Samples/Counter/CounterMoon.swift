import SwiftUI

@objc(CounterMoon) final class CounterMoon: NSObject, OrbitMoon {
    private let host: any OrbitHost

    init(host: any OrbitHost) {
        self.host = host
    }

    func start() {}
    func stop() {}
    func cleanUp() {}

    func makeViewController() -> NSViewController {
        NSHostingController(rootView: CounterView(host: host))
    }
}

private struct CounterView: View {
    let host: any OrbitHost
    @AppStorage private var count: Int

    init(host: any OrbitHost) {
        self.host = host
        _count = AppStorage(wrappedValue: 0, "count", store: host.defaults)
    }

    var body: some View {
        VStack {
            Text(count, format: .number).font(.largeTitle)
            Button("Count") {
                count += 1
                host.log("Clicked: \(count)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
