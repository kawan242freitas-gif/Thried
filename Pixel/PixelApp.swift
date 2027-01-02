import SwiftUI

@main
@MainActor
struct PixelApp: App {
    @StateObject private var model = PixelStore()
    @StateObject private var appLock = PixelAppLockController()
    @StateObject private var shakeFeedback = PixelShakeFeedbackController()
    @StateObject private var floatingStatus = PixelStatusFloatingController()
    @AppStorage("pixel.theme.appColor") private var accent = pixelDefaultAccent
    @AppStorage(PixelAppAppearanceMode.storageKey) private var appearance = PixelAppAppearanceMode.dark.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some Scene {
        WindowGroup { PixelAppLockHost{PixelShakeFeedbackHost{PixelStatusFloatingHost{RootView()}}}.environmentObject(appLock).environmentObject(shakeFeedback).environmentObject(model).environmentObject(floatingStatus).tint(pixelAccessibleAccent(accent)).environment(\.pixelAccent,pixelAccessibleAccent(accent)).preferredColorScheme((PixelAppAppearanceMode(rawValue:appearance) ?? .dark).scheme).transaction { if reduceMotion { $0.animation=nil;$0.disablesAnimations=true } } }
    }
}
