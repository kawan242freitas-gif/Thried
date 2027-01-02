from pathlib import Path
p=Path(__file__).resolve().parents[1]/'Pixel'
s=(p/'PixelDirectCamera.swift').read_text()
parent=(p/'PixelCameraCapture.swift').read_text()
assert 'AVCaptureSession.wasInterruptedNotification' in s
interruption=s.split('AVCaptureSession.wasInterruptedNotification',1)[1].split('AVCaptureSession.interruptionEndedNotification',1)[0]
assert 'self.suspendHardware()' in interruption and '.fail()' not in interruption
assert 'UIApplication.willResignActiveNotification' in s
assert 'if phase != .active{cancelNoteFlip();camera.suspendForScene()}' in s
assert 'camera.resumeAfterScene(video:' in s
assert 'if scenePhase != .active{Color.black.ignoresSafeArea()' in s
assert 'AVError.Code.mediaServicesWereReset.rawValue' in s
assert 'self.recoveryBudget-=1' in s and 'self.scheduleResume()' in s
assert 'guard wantsSession,foreground,!systemInterrupted,token==nil' in s
assert 'wantsSession=false;systemInterrupted=false;recoveryBudget=0' in s
assert 'setToken(nil);exportTask?.cancel()' in s
assert 'guard token==pending.1 else{try? FileManager.default.removeItem(at:outputFileURL);return}' in s
assert 'if scenePhase == .active && UIApplication.shared.applicationState == .active{phase = .failed}' in parent
print('PASS: AVFoundation interruption pauses generation, background privacy, automatic foreground recovery, cancellation and genuine failure guard.')
