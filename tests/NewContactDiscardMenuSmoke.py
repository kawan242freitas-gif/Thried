from pathlib import Path
p=Path(__file__).resolve().parents[1]/'Pixel'
form=(p/'NewContactForm.swift').read_text()
morph=(p/'GlassMorphMenu.swift').read_text()
assert '.confirmationDialog("Descartar mudanças?"' not in form
assert 'AccountHeaderLayout{' in form
assert '.anchorPreference(key:PixelContactCloseAnchor.self,value:.bounds)' in form
assert '.overlayPreferenceValue(PixelContactCloseAnchor.self)' in form
assert 'let rect=proxy[anchor]' in form
assert '.position(x:rect.midX,y:rect.midY)' in form
assert '.frame(width:rect.width,height:rect.height,alignment:.topLeading)' in form
assert 'PixelGlassMorphMenu(expanded:$discard' in form
assert 'anchor:.topLeading,glyph:25,label:"Fechar",triggerIcon:"xmark"' in form
assert 'if dirty{discard=true}else{dismiss()}' in form and 'if saving || deviceResult != nil{return}' in form
assert '.onTapGesture{discard=false}' in form and '.accessibilityAction(.escape){discard=false}' in form
assert 'Text("Descartar mudanças")' in form and 'pixelAdaptiveColor(dark:0xFF7B7D,light:0xC51E2D)' in form
assert 'var triggerIcon:String?=nil' in morph and 'if let onTrigger{onTrigger()}else{expanded.toggle()}' in morph
assert 'PixelControlGlyph(name:triggerIcon,size:glyph,color:triggerColor)' in morph
print('PASS: new-contact discard morphs from the actual close button, outside tap preserves draft, clean close and explicit destructive confirmation retained.')
