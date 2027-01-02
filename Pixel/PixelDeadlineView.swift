import SwiftUI
import UIKit
import Combine

struct PixelDeadlineKey:Equatable{
    let deadline:Date?
    let active:Bool
    let clockRevision:UUID
}

/// Render immediately and at the deadline, not once per second. Re-evaluate
/// absolute dates after clock changes and return from the background.
struct PixelDeadlineView<Content:View>:View{
    let deadline:Date?
    @ViewBuilder let content:(Date)->Content
    @Environment(\.pixelChatPassive) private var passive
    @Environment(\.scenePhase) private var scene
    @State private var now=Date()
    @State private var clockRevision=UUID()
    private var key:PixelDeadlineKey{.init(deadline:deadline,active:scene == .active,clockRevision:clockRevision)}
    var body:some View{
        if passive{content(Date())}
        else{liveContent}
    }
    private var liveContent:some View{
        content(max(now,Date()))
            .task(id:key){
                now=Date()
                guard scene == .active,let deadline else{return}
                while !Task.isCancelled && now<deadline{
                    do{try await Task.sleep(for:.seconds(max(0.01,deadline.timeIntervalSinceNow)),tolerance:.milliseconds(80))}
                    catch{return}
                    guard !Task.isCancelled else{return}
                    now=Date()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)){_ in
                now=Date();clockRevision=UUID()
            }
    }
}
