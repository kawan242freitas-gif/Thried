import SwiftUI

extension Conversation {
    var unreadBoundary:PixelUnreadBoundary?{
        guard unread>0,manuallyUnread != true else{return nil}
        return PixelUnreadBoundary(unreadCount:unread,manuallyUnread:manuallyUnread==true,
            incomingIDs:Array(messages.reversed().lazy.filter{!$0.mine}.prefix(unread).map(\.id).reversed()))
    }
}

/// The divider is an in-flow glass strip, never a floating banner or a bubble.
struct PixelUnreadMessageBand:View{
    let count:Int
    var body:some View{
        Text(PixelUnreadBoundary.label(count:count))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal,12).padding(.vertical,6)
            .frame(maxWidth:.infinity,minHeight:30)
            .background{
                Rectangle().fill(.black.opacity(0.24))
                    .pixelGlass(Rectangle(),tint:.black.opacity(0.28))
            }
            .overlay(alignment:.top){
                Rectangle().fill(.white.opacity(0.14)).frame(height:0.5)
            }
            .overlay(alignment:.bottom){
                Rectangle().fill(.white.opacity(0.10)).frame(height:0.5)
            }
            .environment(\.colorScheme,.dark)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("chat.unread.divider")
            .allowsHitTesting(false)
    }
}
