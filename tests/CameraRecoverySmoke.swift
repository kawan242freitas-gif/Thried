import Foundation

@main struct CameraRecoverySmoke{
    static func main(){
        func check(_ wanted:Bool,_ active:Bool,_ interrupted:Bool,_ ready:Bool,_ retries:Int,_ expected:PixelCameraRecoveryDecision){
            precondition(PixelCameraRecoveryPolicy.decision(wanted:wanted,active:active,interrupted:interrupted,ready:ready,retries:retries)==expected)
        }
        check(false,true,false,true,0,.ignore)
        check(true,false,false,true,0,.waitForSystem)
        check(true,true,true,true,0,.waitForSystem)
        check(true,true,false,false,3,.retry)
        check(true,true,false,false,1,.retry)
        check(true,true,false,false,0,.fail)
        check(true,true,false,true,3,.fail)
        print("PASS: expected interruptions never fail, explicit close cannot resume, bounded recovery and real foreground failure.")
    }
}
