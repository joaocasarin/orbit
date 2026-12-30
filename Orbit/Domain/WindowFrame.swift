import CoreGraphics

enum WindowFrame {
    static func fitting(_ content: CGSize, from frame: CGRect, in visible: CGRect) -> CGRect {
        let width = min(content.width, visible.width)
        let height = min(content.height, visible.height)
        return CGRect(
            x: min(max(frame.midX - width / 2, visible.minX), visible.maxX - width),
            y: min(max(frame.maxY - height, visible.minY), visible.maxY - height),
            width: width, height: height
        )
    }
}
