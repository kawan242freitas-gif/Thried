import SwiftUI
import Speech
import UIKit

enum PixelVoiceLanguages {
    static let pairs:[(String,String)]=[
        ("português (Brasil)","pt-BR"),("inglês (Austrália)","en-AU"),("inglês (Canadá)","en-CA"),
        ("inglês (Estados Unidos)","en-US"),("inglês (Irlanda)","en-IE"),("inglês (Nova Zelândia)","en-NZ"),
        ("inglês (Reino Unido)","en-GB"),("inglês (Singapura)","en-SG"),("inglês (África do Sul)","en-ZA"),
        ("inglês (Índia)","en-IN"),("chinês (Taiwan)","zh-TW"),("coreano (Coreia do Sul)","ko-KR"),
        ("espanhol (Espanha)","es-ES"),("espanhol (Estados Unidos)","es-US"),("espanhol (México)","es-MX"),
        ("francês (Bélgica)","fr-BE"),("francês (Canadá)","fr-CA"),("francês (França)","fr-FR"),
        ("francês (Suíça)","fr-CH"),("italiano (Itália)","it-IT"),("italiano (Suíça)","it-CH"),("japonês (Japão)","ja-JP")
    ]
    static func locale(_ label:String)->Locale {
        Locale(identifier:pairs.first{$0.0==label}?.1 ?? "pt-BR")
    }
}

// Audio data is explicitly selected by the user. Never fall back to a
// recognition request that sends voice recordings over the network.
@MainActor final class PixelVoiceTranscriber:ObservableObject {
    @Published private(set) var processingID:UUID?
    private var identity=UUID()
    private var recognizer:SFSpeechRecognizer?
    private var task:SFSpeechRecognitionTask?
    private var file:URL?
    func start(message:Message,language:String,onDone:@escaping(String)->Void,onError:@escaping(String)->Void) {
        cancel()
        guard let audio=message.recordedAudio,!audio.isEmpty else {
            onError("Não existe áudio original para transcrever.");return
        }
        let token=UUID();identity=token;processingID=message.id
        guard let recognizer=SFSpeechRecognizer(locale:PixelVoiceLanguages.locale(language)),
              recognizer.supportsOnDeviceRecognition else {
            cancel();onError("O iPhone não oferece transcrição local para este idioma.");return
        }
        self.recognizer=recognizer
        SFSpeechRecognizer.requestAuthorization{ status in
            DispatchQueue.main.async {
                guard self.identity==token else{return}
                guard status == .authorized else {
                    self.cancel();onError("Permita Reconhecimento de Fala nos Ajustes do iPhone para transcrever.");return
                }
                guard recognizer.isAvailable,recognizer.supportsOnDeviceRecognition else{
                    self.cancel();onError("Reconhecimento de fala local indisponível neste momento.");return
                }
                let url=FileManager.default.temporaryDirectory.appendingPathComponent("pixel-transcript-"+token.uuidString+".m4a")
                do {
                    try audio.write(to:url,options:[.atomic,.completeFileProtection])
                } catch {
                    self.cancel();onError("Não foi possível abrir o áudio local.");return
                }
                self.file=url
                let request=SFSpeechURLRecognitionRequest(url:url)
                request.requiresOnDeviceRecognition=true
                request.shouldReportPartialResults=false
                self.task=recognizer.recognitionTask(with:request){ result,error in
                    let final=result?.isFinal == true ? result?.bestTranscription.formattedString:nil
                    DispatchQueue.main.async {
                        guard self.identity==token else{return}
                        if let final,!final.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                            self.cancel();onDone(final)
                        } else if error != nil || result?.isFinal==true {
                            self.cancel();onError("Não foi possível reconhecer a fala neste áudio.")
                        }
                    }
                }
                DispatchQueue.main.asyncAfter(deadline:.now()+75) {
                    guard self.identity==token else{return}
                    self.cancel();onError("A transcrição demorou demais. Tente novamente.")
                }
            }
        }
    }
    func cancel() {
        identity=UUID()
        task?.cancel();task=nil;recognizer=nil
        if let file {try? FileManager.default.removeItem(at:file)}
        file=nil;processingID=nil
    }
}

struct PixelVoiceTranscriptIntro:View {
    @Environment(\.dismiss) private var dismiss
    @State private var more=false
    let onChoose:()->Void
    var body:some View {
        VStack(spacing:16) {
            HStack{Spacer();AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
                .padding(.horizontal,16)
            ZStack{
                RoundedRectangle(cornerRadius:17).fill(Color(red:0.08,green:0.80,blue:0.32))
                    .frame(width:82,height:106)
                    .overlay{VStack(spacing:13){ForEach(0..<3,id:\.self){_ in Capsule().fill(.black.opacity(0.74)).frame(width:56,height:1.6)}}}
                    .rotationEffect(.degrees(16)).offset(x:34)
                RoundedRectangle(cornerRadius:23).fill(Color(red:0.98,green:0.96,blue:0.90))
                    .frame(width:88,height:68)
                    .overlay{HStack(spacing:4){ForEach(0..<11,id:\.self){i in Capsule().fill(.black).frame(width:1.8,height:CGFloat([15,24,16,29,18,12,25,18,28,16,23][i]))}}}
                    .rotationEffect(.degrees(-16)).offset(x:-35,y:12)
                Image(systemName:"mic.fill").font(.system(size:33,weight:.medium)).foregroundStyle(Color(red:0.86,green:0.99,blue:0.83)).rotationEffect(.degrees(16)).offset(x:-48,y:-45)
            }.frame(height:111).accessibilityHidden(true)
            Text("Leia suas mensagens de\nvoz com as transcrições").font(.system(size:25,weight:.bold)).multilineTextAlignment(.center)
            Text("As transcrições de gravações reais são processadas exclusivamente no iPhone, quando o reconhecimento local estiver disponível. O Pixel ainda não possui criptografia de ponta a ponta.").font(.system(size:16)).multilineTextAlignment(.center).padding(.horizontal,24)
            Button("Saiba mais"){more=true}.foregroundStyle(pixelGreen).font(.system(size:15,weight:.semibold))
            AccountPrimaryButton(title:"Escolher idioma"){onChoose()}.padding(.horizontal,16)
            Spacer(minLength:0)
        }.padding(.top,14).background(accountSheetBackground)
            .presentationDetents([.height(455),.large]).pixelBottomSheetLayout([.height(455),.large], radius: 36, grabber: false).presentationCornerRadius(36).presentationDragIndicator(.hidden)
            .alert("Transcrição no dispositivo",isPresented:$more){Button("OK",role:.cancel){}}message:{Text("O Pixel não envia o áudio a um serviço remoto. A transcrição poderá conter erros e depende do idioma disponível no iPhone.")}
    }
}
