from pathlib import Path
p=Path(__file__).resolve().parents[1]/'Pixel'
s=(p/'PixelDirectCamera.swift').read_text()
geometry=(p/'PixelVideoNoteCameraGeometry.swift').read_text()
assert 'if selectedMode==2{videoNoteCameraLayout}' in s
note=s.split('private var videoNoteCameraLayout:some View',1)[1].split('private func galleryStrip',1)[0]
assert 'PixelDirectCameraPreview(session:camera.session' in note
assert '.frame(width:g.diameter,height:g.diameter)' in note and '.clipShape(Circle())' in note
assert '.position(g.previewCenter)' in note and 'Color(white:0.052)' in note
assert 'galleryStrip' not in note and 'Abrir galeria' not in note
assert 'TimelineView(.periodic(from:.now,by:1))' in note
assert 'String(format:"%02d:%02d",seconds/60,seconds%60)' in note
assert 'chatShutter.position(x:g.width/2,y:g.shutterY)' in note
assert 'if !camera.frontCamera && !camera.recording' in note
assert 'PixelCameraNoteBlur(progress:noteFlipBlur)' in note
assert 'while camera.busy' in note and 'noteFlipInFlight' in note
assert 'flipBlurIn' in note and 'flipBlurOut' in note
assert 'if reduceMotion{camera.flip();return}' in note
assert 'UIBlurEffect(style:.systemMaterialDark)' in s and 'view.isUserInteractionEnabled=false' in s
assert 'animatableData:Double' in s and 'animator?.fractionComplete=amount' in s
assert 'selectedMode==2 ? 59.5:119.5' in s
assert 'device.automaticallyEnablesLowLightBoostWhenAvailable=enabled' in s
assert 'device.setExposureTargetBias(bias,completionHandler:nil)' in s
assert 'width*0.90' in geometry and 'height*0.474' in geometry
assert 'height*0.824' in geometry and 'height*0.923' in geometry
print('PASS: actual circular camera preview, distinct photo/video paths, always-visible timer, supported hardware actions, smooth bounded flip, and 60-second limit.')
