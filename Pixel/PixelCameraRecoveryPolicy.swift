import Foundation

/// Only a real foreground capture failure becomes the retry/error page.
/// Expected OS interruptions pause capture and discard unfinished drafts.
enum PixelCameraRecoveryDecision:Equatable{
    case ignore,waitForSystem,retry,fail
}
enum PixelCameraRecoveryPolicy{
    static func decision(wanted:Bool,active:Bool,interrupted:Bool,ready:Bool,retries:Int)->PixelCameraRecoveryDecision{
        guard wanted else{return .ignore}
        guard active,!interrupted else{return .waitForSystem}
        return !ready && retries>0 ? .retry:.fail
    }
}
