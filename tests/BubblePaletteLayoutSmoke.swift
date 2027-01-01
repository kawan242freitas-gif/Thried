import Foundation

@main
struct BubblePaletteLayoutSmoke {
    static func main() {
        let epsilon: CGFloat = 0.00001
        let rowCount = 11
        let reference = PixelBubblePaletteLayout(width: 374, height: 362, rowCount: rowCount)
        precondition(reference.visibleRows == 4, "Reference must show four whole rows")
        precondition(abs(reference.diameter - 56.5) < epsilon)
        precondition(abs(reference.cellSize - 63.5) < epsilon)
        for width in [CGFloat(240), 280, 320, 355, 374, 390, 430, 768, 1024] {
            for height in stride(from: 30.0, through: 900.0, by: 5.0).map({ CGFloat($0) }) {
                let layout = PixelBubblePaletteLayout(width: width, height: height, rowCount: rowCount)
                precondition(layout.visibleRows >= 1 && layout.visibleRows <= rowCount)
                let usableHeight = height - layout.topInset - layout.bottomInset
                precondition(layout.viewportHeight <= usableHeight + epsilon)
                precondition(layout.cellSize >= layout.diameter)
                precondition(4 * layout.cellSize + 3 * layout.horizontalGap <= width - 32 + epsilon)
                let completeRowsHeight = CGFloat(layout.visibleRows) * layout.cellSize + CGFloat(layout.visibleRows - 1) * layout.verticalGap
                precondition(abs(layout.viewportHeight - completeRowsHeight) < epsilon)
                let pitch = layout.cellSize + layout.verticalGap
                let contentHeight = CGFloat(rowCount) * layout.cellSize + CGFloat(rowCount - 1) * layout.verticalGap
                let lastOffset = contentHeight - layout.viewportHeight
                precondition(abs(lastOffset - CGFloat(rowCount - layout.visibleRows) * pitch) < epsilon)
                if layout.visibleRows < rowCount {
                    precondition(completeRowsHeight + pitch > usableHeight - epsilon)
                }
            }
        }
        let empty = PixelBubblePaletteLayout(width: 374, height: 0, rowCount: rowCount)
        precondition(empty.visibleRows == 0 && empty.viewportHeight == 0)
        print("PASS: palette displays complete rows, preserves selection ring, and aligns first/last scroll stops")
    }
}
