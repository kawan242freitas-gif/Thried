import SwiftUI

/// Bottom confirmation instead of the system popover/arrow. The draft is
/// preserved until the destructive button is deliberately selected.
struct PixelFeedbackDiscardOverlay:View{
    let onDiscard:()->Void
    let onContinue:()->Void
    private let card=pixelAdaptiveColor(dark:0x3E4242,light:0xF7F7F7)
    private let cancelCard=pixelAdaptiveColor(dark:0x222625,light:0xFFFFFF)
    private let destructive=pixelAdaptiveColor(dark:0xFF4F61,light:0xBD2636)

    var body:some View{
        ZStack(alignment:.bottom){
            Color.black.opacity(0.74).ignoresSafeArea()
                .contentShape(Rectangle()).onTapGesture(perform:onContinue)
                .accessibilityLabel("Continuar editando")
                .transition(.opacity)
            VStack(spacing:8){
                VStack(spacing:0){
                    Text("Seu feedback não será salvo")
                        .font(.system(size:13.5)).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center).padding(.horizontal,12).frame(minHeight:42)
                    Button(role:.destructive,action:onDiscard){
                        Text("Descartar feedback").font(.system(size:20))
                            .foregroundStyle(destructive)
                            .frame(maxWidth:.infinity,minHeight:60)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                .frame(maxWidth:.infinity)
                .background(card,in:RoundedRectangle(cornerRadius:16))
                Button(role:.cancel,action:onContinue){
                    Text("Continuar editando").font(.system(size:20,weight:.semibold))
                        .foregroundStyle(pixelInk)
                        .frame(maxWidth:.infinity,minHeight:57)
                        .background(cancelCard,in:RoundedRectangle(cornerRadius:16))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal,10).padding(.bottom,10)
            .frame(maxWidth:.infinity)
            .transition(.move(edge:.bottom).combined(with:.opacity))
            .accessibilityElement(children:.contain)
            .accessibilityAction(.escape,onContinue)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
    }
}
