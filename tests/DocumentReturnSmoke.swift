import Foundation

@main struct DocumentReturnSmoke{
    static func main(){
        var step=PixelDocumentStep.menu
        step.cancelled(.menu)
        guard case .returning(let ticket,let timing)=step else{fatalError("menu cancellation must restore")}
        precondition(timing == .menu && timing.delay(reduceMotion:false)==40)
        precondition(timing.delay(reduceMotion:false) < PixelDocumentStep.ReturnTiming.systemPhotos.delay(reduceMotion:false))
        precondition(PixelDocumentStep.ReturnTiming.riseDuration<0.50)
        precondition(step.canRestore(ticket:ticket,visible:true,busy:false))
        precondition(!step.canRestore(ticket:ticket,visible:true,busy:true))
        precondition(!step.canRestore(ticket:ticket,visible:false,busy:false))
        step.cancelled(.menu)
        precondition(step.canRestore(ticket:ticket,visible:true,busy:false))
        step = .files;step.cancelled(.files)
        guard case .returning(let next,let picker)=step else{fatalError("file cancellation must restore")}
        precondition(next != ticket && picker == .picker)
        precondition(!step.canRestore(ticket:ticket,visible:true,busy:false))
        step = .systemPhotos;step.cancelled(.systemPhotos)
        guard case .returning(_,let photos)=step else{fatalError("system photos cancellation must restore")}
        precondition(photos == .systemPhotos && photos.delay(reduceMotion:false)==360)
        step = .idle;step.cancelled(.menu)
        precondition(step == .idle)
        print("PASS: fast menu return, retained PhotosPicker debounce, unique cancellation tickets and busy/visibility guards")
    }
}
