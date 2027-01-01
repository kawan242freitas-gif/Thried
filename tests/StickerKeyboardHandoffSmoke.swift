import Foundation
@main struct StickerKeyboardHandoffSmoke{
    static func main(){
        for target in [CGFloat(0),180,249,294,328,370]{
            for occupied in stride(from:CGFloat(0),through:420,by:2){
                let g=PixelStickerHandoffGeometry(target:target,occupied:occupied)
                precondition(abs(g.reservation+occupied-max(target,occupied))<0.001)
                for phase in [PixelStickerKeyboardPhase.idle,.toKeyboard,.toStickers]{
                    for wants in [true,false]{
                        for focus in [true,false]{
                            let visible=g.showsStickerContent(phase:phase,wantsStickers:wants,focused:focus)
                            precondition(visible == (phase == .idle && wants && !focus && occupied<=2))
                        }
                    }
                }
                if occupied>2{precondition(!g.canFinish(phase:.toStickers,focused:false,nativeSettled:false))}
                if occupied<max(0,target-3){precondition(!g.canFinish(phase:.toKeyboard,focused:true,nativeSettled:true))}
                precondition(!g.canFinish(phase:.toKeyboard,focused:true,nativeSettled:false))
                precondition(!g.canFinish(phase:.toStickers,focused:true,nativeSettled:true))
            }
        }
        let resting=PixelStickerHandoffGeometry(target:294,occupied:0)
        precondition(resting.canFinish(phase:.toStickers,focused:false,nativeSettled:false))
        let keyboard=PixelStickerHandoffGeometry(target:294,occupied:294)
        precondition(keyboard.canFinish(phase:.toKeyboard,focused:true,nativeSettled:true))
        print("PASS: exclusive keyboard/sticker artwork, complement reservation and directional completion")
    }
}
