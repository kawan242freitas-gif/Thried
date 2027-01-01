import Foundation

@main struct BottomSheetGeometrySmoke {
    static func main() {
        let archive: [PixelBottomSheetStop] = [.height(240), .large]
        precondition(PixelBottomSheetStop.height(240).resolve(available: 760) == 240)
        precondition(PixelBottomSheetStop.medium.resolve(available: 760) == 380)
        precondition(PixelBottomSheetStop.fraction(0.60).resolve(available: 760) == 456)
        precondition(PixelBottomSheetStop.large.resolve(available: 760) == 760)
        precondition(PixelBottomSheetStop.palette.resolve(available: 760) == 426)
        precondition(PixelBottomSheetStop.groupIntro.resolve(available: 600) == 600)
        precondition(PixelBottomSheetStop.palette.resolve(available: 500) == 310)
        precondition(PixelBottomSheetStop.height(590).resolve(available: 320) == 320)
        precondition(PixelBottomSheetGeometry.ordered([.large, .height(240)], available: 760) == archive)
        precondition(PixelBottomSheetGeometry.ordered([], available: 760) == [.large])
        precondition(PixelBottomSheetGeometry.destination(stops: archive, current: .height(240), available: 760, translation: -100, predicted: -150) == .large)
        precondition(PixelBottomSheetGeometry.destination(stops: archive, current: .large, available: 760, translation: 100, predicted: 150) == .height(240))
        precondition(PixelBottomSheetGeometry.destination(stops: archive, current: .height(240), available: 760, translation: 100, predicted: 150) == nil)
        precondition(PixelBottomSheetGeometry.destination(stops: archive, current: .height(240), available: 760, translation: 12, predicted: 20) == .height(240))
        precondition(PixelBottomSheetGeometry.destination(stops: [.palette], current: .palette, available: 760, translation: -95, predicted: -130) == .palette)
        for size in stride(from: 250.0, through: 1000.0, by: 25) {
            for stop in [PixelBottomSheetStop.height(590), .fraction(0.60), .medium, .large, .palette, .groupIntro] {
                let height = stop.resolve(available: size)
                precondition(height > 0 && height <= size)
            }
        }
        print("PASS: compact, medium, large and custom detents; expand, collapse, dismissal and safe bounds")
    }
}
