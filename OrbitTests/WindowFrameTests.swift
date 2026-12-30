import CoreGraphics
import Testing
@testable import Orbit

struct WindowFrameTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func growsFromItsTopCenter() {
        let frame = WindowFrame.fitting(CGSize(width: 460, height: 504), from: CGRect(x: 500, y: 300, width: 380, height: 440), in: screen)
        #expect(frame == CGRect(x: 460, y: 236, width: 460, height: 504))
    }

    @Test func staysOnTheDisplay() {
        let size = CGSize(width: 460, height: 504)
        let frame = WindowFrame.fitting(size, from: CGRect(x: 1060, y: 0, width: 380, height: 440), in: screen)
        #expect(frame == CGRect(x: 980, y: 0, width: 460, height: 504))
    }

    @Test func neverLargerThanTheDisplay() {
        let size = CGSize(width: 3000, height: 3000)
        let frame = WindowFrame.fitting(size, from: CGRect(x: 500, y: 300, width: 380, height: 440), in: screen)
        #expect(frame == screen)
    }
}
