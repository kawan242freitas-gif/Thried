import Foundation

enum PixelBottomSheetStop: Equatable, Hashable {
    case height(CGFloat), fraction(CGFloat), medium, large, palette, groupIntro

    func resolve(available: CGFloat) -> CGFloat {
        let maximum = max(1, available)
        let desired: CGFloat
        switch self {
        case .height(let points): desired = points
        case .fraction(let fraction): desired = maximum * fraction
        case .medium: desired = maximum * 0.5
        case .large: desired = maximum
        case .palette: desired = min(426, maximum * 0.62)
        case .groupIntro: desired = max(638, maximum * 0.84)
        }
        return min(maximum, max(1, desired))
    }
}

enum PixelBottomSheetGeometry {
    static func ordered(_ stops: [PixelBottomSheetStop], available: CGFloat) -> [PixelBottomSheetStop] {
        let values = stops.isEmpty ? [.large] : stops
        return values.sorted { $0.resolve(available: available) < $1.resolve(available: available) }
    }

    // A header drag changes just one resting height, or dismisses from the
    // smallest detent. A small drag returns the sheet to its current position.
    static func destination(stops: [PixelBottomSheetStop], current: PixelBottomSheetStop,
                            available: CGFloat, translation: CGFloat, predicted: CGFloat) -> PixelBottomSheetStop? {
        let values = ordered(stops, available: available)
        let index = values.firstIndex(of: current) ?? 0
        guard translation.isFinite, predicted.isFinite, abs(translation) >= 16 else { return values[index] }
        let distance = abs(translation) + (translation * predicted > 0 ? min(130, abs(predicted - translation) * 0.32) : 0)
        if translation > 0 {
            if index == 0 { return distance >= 70 ? nil : values[index] }
            return distance >= 40 ? values[index - 1] : values[index]
        }
        return index + 1 < values.count && distance >= 40 ? values[index + 1] : values[index]
    }
}
