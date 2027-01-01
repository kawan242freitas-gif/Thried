import SwiftUI
import UIKit

// iOS 26 deliberately insets partial-height system sheets. A transparent
// full-screen SwiftUI presentation keeps the native dismissal environment and
// nested presentation lifecycle while letting Thried own the panel's outline.
// Older iOS versions and iPad retain their original native sheets.
enum PixelBottomSheetSurfaceStyle: Equatable {
    case standard, card, background, attachment
    var color: Color {
        switch self {
        case .standard: return accountSheetBackground
        case .card: return accountSheetCard
        case .background: return pixelBackground
        case .attachment: return pixelAdaptiveColor(dark: 0x171818, light: 0xF5F5F5)
        }
    }
}

struct PixelBottomSheetConfiguration: Equatable {
    let stops: [PixelBottomSheetStop]
    let radius: CGFloat
    let grabber: Bool?
    let dim: Bool
    let style: PixelBottomSheetSurfaceStyle
    static let fallback = Self(stops: [.large], radius: 38, grabber: false, dim: true, style: .standard)
}

private struct PixelBottomSheetConfigurationKey: PreferenceKey {
    static var defaultValue: PixelBottomSheetConfiguration? { nil }
    static func reduce(value: inout PixelBottomSheetConfiguration?, nextValue: () -> PixelBottomSheetConfiguration?) {
        if let next = nextValue() { value = next }
    }
}

private struct PixelBottomSheetLevelKey: EnvironmentKey {
    static let defaultValue: PixelBottomSheetStop? = nil
}

extension EnvironmentValues {
    var pixelBottomSheetLevel: PixelBottomSheetStop? {
        get { self[PixelBottomSheetLevelKey.self] }
        set { self[PixelBottomSheetLevelKey.self] = newValue }
    }
}

extension View {
    func pixelBottomSheetLayout(_ stops: [PixelBottomSheetStop], radius: CGFloat = 38,
                                grabber: Bool? = nil, dim: Bool = true,
                                style: PixelBottomSheetSurfaceStyle = .standard) -> some View {
        preference(key: PixelBottomSheetConfigurationKey.self,
                   value: PixelBottomSheetConfiguration(stops: stops, radius: radius, grabber: grabber, dim: dim, style: style))
    }

    @MainActor @ViewBuilder func pixelBottomSheet<Sheet: View>(isPresented: Binding<Bool>,
                        onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Sheet) -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .phone {
            self.fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
                PixelBottomSheetHost(content: content()).presentationBackground(.clear)
            }
        } else {
            self.sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        }
    }

    @MainActor @ViewBuilder func pixelBottomSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>,
                        onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .phone {
            self.fullScreenCover(item: item, onDismiss: onDismiss) { value in
                PixelBottomSheetHost(content: content(value)).presentationBackground(.clear)
            }
        } else {
            self.sheet(item: item, onDismiss: onDismiss, content: content)
        }
    }
}

private struct PixelBottomSheetHost<Content: View>: View {
    let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var configuration: PixelBottomSheetConfiguration?
    @State private var selected: PixelBottomSheetStop?
    @State private var translation: CGFloat = 0
    @State private var ready = false

    private var config: PixelBottomSheetConfiguration { configuration ?? .fallback }
    private var animation: Animation? { reduceMotion ? nil : .snappy(duration: 0.3) }

    var body: some View {
        GeometryReader { proxy in
            let available = max(1, proxy.size.height - 8)
            let stops = PixelBottomSheetGeometry.ordered(config.stops, available: available)
            let current = selected.flatMap { stops.contains($0) ? $0 : nil } ?? stops[0]
            let shape = UnevenRoundedRectangle(topLeadingRadius: config.radius, topTrailingRadius: config.radius)
            let restingHeight = current.resolve(available: available)
            let contentHeight = max(1, min(available, restingHeight + max(0, -translation)))
            let restingTop = proxy.frame(in: .global).maxY - restingHeight
            ZStack(alignment: .bottom) {
                // The backdrop is separate from the full-width panel and
                // doesn't clip the Home indicator or alter the previous screen.
                Color.black.opacity(config.dim ? (colorScheme == .dark ? 0.45 : 0.22) : 0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { if config.dim { dismiss() } }
                    .accessibilityHidden(true)
                content
                    .environment(\.pixelBottomSheetLevel, current)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .frame(width: proxy.size.width, height: contentHeight)
                    .clipShape(shape)
                    .background {
                        shape.fill(config.style.color)
                            .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
                    }
                    .overlay(alignment: .top) {
                        if config.grabber ?? (stops.count > 1) {
                            Capsule().fill(pixelMuted.opacity(0.45))
                                .frame(width: 55, height: 3.5)
                                .padding(.top, 6)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .shadow(color: .black.opacity(config.dim ? 0.15 : 0), radius: 15, x: 0, y: -5)
                    .offset(y: max(0, translation))
                    .opacity(ready ? 1 : 0)
                    .simultaneousGesture(headerDrag(stops: stops, current: current, available: available, restingTop: restingTop))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .onAppear { DispatchQueue.main.async { ready = true } }
            .onPreferenceChange(PixelBottomSheetConfigurationKey.self) { next in
                // Choosing an option may replace a compact menu with a large
                // editor. Retain a valid selected detent, otherwise use its
                // new smallest resting height (or full height).
                withAnimation(configuration == nil ? nil : animation) {
                    configuration = next
                    if next != nil { ready = true }
                    if let selected, !(next ?? .fallback).stops.contains(selected) { self.selected = nil }
                }
            }
        }
    }

    private func headerDrag(stops: [PixelBottomSheetStop], current: PixelBottomSheetStop, available: CGFloat, restingTop: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                guard value.startLocation.y >= restingTop - 2, value.startLocation.y < restingTop + 54,
                      abs(value.translation.height) > abs(value.translation.width) else { return }
                translation = value.translation.height
            }
            .onEnded { value in
                guard value.startLocation.y >= restingTop - 2, value.startLocation.y < restingTop + 54,
                      abs(value.translation.height) > abs(value.translation.width) else {
                    withAnimation(animation) { translation = 0 }
                    return
                }
                let target = PixelBottomSheetGeometry.destination(stops: stops, current: current,
                    available: available, translation: value.translation.height,
                    predicted: value.predictedEndTranslation.height)
                if let target {
                    withAnimation(animation) { selected = target; translation = 0 }
                } else { dismiss() }
            }
    }
}

private struct PixelNativeSheetBackgroundModifier: ViewModifier {
    @Environment(\.pixelBottomSheetLevel) private var level
    let color: Color
    @ViewBuilder func body(content: Content) -> some View {
        if level == nil { content.presentationBackground(color) }
        else { content }
    }
}

extension View {
    func pixelNativeSheetBackground(_ color: Color) -> some View {
        modifier(PixelNativeSheetBackgroundModifier(color: color))
    }
}
