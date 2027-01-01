import SwiftUI
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

private struct PixelTranslationLanguage:Identifiable,Equatable {
    let id:String
    let label:String
    let short:String
    static let catalog:[Self]=[
        .init(id:"de-DE",label:"alemão (Alemanha)",short:"alemão"),
        .init(id:"ar-AE",label:"árabe (Emirados Árabes Unidos)",short:"árabe"),
        .init(id:"zh-Hans-CN",label:"chinês (China continental)",short:"chinês"),
        .init(id:"zh-Hant-TW",label:"chinês (Taiwan)",short:"chinês"),
        .init(id:"ko-KR",label:"coreano (Coreia do Sul)",short:"coreano"),
        .init(id:"es-ES",label:"espanhol (Espanha)",short:"espanhol"),
        .init(id:"fr-FR",label:"francês (França)",short:"francês"),
        .init(id:"hi-IN",label:"hindi (Índia)",short:"hindi"),
        .init(id:"nl-NL",label:"holandês (Países Baixos)",short:"holandês"),
        .init(id:"id-ID",label:"indonésio (Indonésia)",short:"indonésio"),
        .init(id:"en-US",label:"inglês (Estados Unidos)",short:"inglês"),
        .init(id:"en-GB",label:"inglês (Reino Unido)",short:"inglês"),
        .init(id:"it-IT",label:"italiano (Itália)",short:"italiano"),
        .init(id:"ja-JP",label:"japonês (Japão)",short:"japonês"),
        .init(id:"pl-PL",label:"polonês (Polônia)",short:"polonês"),
        .init(id:"pt-BR",label:"português (Brasil)",short:"português"),
        .init(id:"pt-PT",label:"português (Portugal)",short:"português"),
        .init(id:"ru-RU",label:"russo (Rússia)",short:"russo"),
        .init(id:"th-TH",label:"tailandês (Tailândia)",short:"tailandês"),
        .init(id:"tr-TR",label:"turco (Turquia)",short:"turco"),
        .init(id:"uk-UA",label:"ucraniano (Ucrânia)",short:"ucraniano"),
        .init(id:"vi-VN",label:"vietnamita (Vietnã)",short:"vietnamita")
    ]
    static let portuguese=catalog.first{$0.id=="pt-BR"}!
    static func detected(in text:String)->Self {
        guard let code=NLLanguageRecognizer.dominantLanguage(for:text)?.rawValue else{return portuguese}
        return catalog.first{$0.id.hasPrefix(code+"-") || $0.id==code} ?? portuguese
    }
}
private enum PixelLanguageRoute:String,Identifiable {
    case from="Traduzir de",to="Traduzir para"
    var id:String{rawValue}
}
private struct PixelTranslationLanguagePicker:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let title:String
    let selected:PixelTranslationLanguage
    let onSelect:(PixelTranslationLanguage)->Void
    @State private var search=""
    private var results:[PixelTranslationLanguage] {
        PixelTranslationLanguage.catalog.filter{
            search.isEmpty || $0.label.range(of:search,options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR")) != nil
        }
    }
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:title,left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
            ScrollView{
                VStack(spacing:0){
                    AccountSectionLabel(title:"Idioma").padding(.top,18).padding(.bottom,9)
                    AccountCard(sheet:true) {
                        ForEach(results){language in
                            Button{
                                onSelect(language);dismiss()
                            }label:{
                                HStack(spacing:8){
                                    Text(language.label).font(.system(size:17)).foregroundStyle(pixelInk).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:4)
                                    if selected==language{Image(systemName:"checkmark").font(.system(size:17,weight:.semibold)).foregroundStyle(accent)}
                                }.padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(selected==language ? .isSelected:[])
                            if language.id != results.last?.id{AccountDivider(leading:16)}
                        }
                        if results.isEmpty{AccountNote(text:"Nenhum idioma encontrado.",centered:true).padding(.vertical,10)}
                    }
                }.padding(.horizontal,16).padding(.bottom,84)
            }.scrollIndicators(.hidden)
                .overlay(alignment:.bottom){
                    PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true)
                        .padding(.horizontal,27).padding(.bottom,18)
                }
        }.padding(.top,15)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
}

struct PixelTranslationOptions:View {
    let text:String
    let onResult:(String,String)->Void
    var body:some View {
        #if canImport(Translation)
        if #available(iOS 18.0,*) {
            PixelTranslationOptions18(text:text,onResult:onResult)
        } else {
            PixelTranslationLegacy(text:text)
        }
        #else
        PixelTranslationLegacy(text:text)
        #endif
    }
}
private struct PixelTranslationLegacy:View {
    @Environment(\.dismiss) private var dismiss
    let text:String
    @State private var native=false
    var body:some View{
        VStack(spacing:18){
            AccountHeader(title:"Opções de tradução",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
            AccountNote(text:"A seleção personalizada de idiomas requer iOS 18. Você pode utilizar a tradução do sistema nas versões compatíveis.",centered:true)
            AccountPrimaryButton(title:"Traduzir"){native=true}.padding(.horizontal,16)
            Spacer()
        }.padding(.top,16).background(accountSheetBackground)
            .presentationDetents([.height(245),.large]).pixelBottomSheetLayout([.height(245),.large], radius: 35).presentationCornerRadius(35)
            .modifier(PixelMessageTranslation(presented:$native,text:text))
    }
}
#if canImport(Translation)
@available(iOS 18.0,*)
private struct PixelTranslationOptions18:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let text:String
    let onResult:(String,String)->Void
    @State private var source=PixelTranslationLanguage.portuguese
    @State private var target=PixelTranslationLanguage.portuguese
    @State private var route:PixelLanguageRoute?
    @State private var configuration:TranslationSession.Configuration?
    @State private var busy=false
    @State private var translationFailed=false
    @State private var sameLanguage=false
    @State private var more=false
    var body:some View {
        VStack(spacing:12) {
            AccountHeader(title:"Opções de tradução",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
            HStack(alignment:.bottom,spacing:11) {
                languageButton(label:"Traduzir de",language:source){route = .from}
                Button{
                    let previous=source;source=target;target=previous
                }label:{
                    Image(systemName:"arrow.left.arrow.right").font(.system(size:21))
                        .frame(width:48,height:48).background(accountSheetCard,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Inverter idiomas").disabled(busy)
                languageButton(label:"Traduzir para",language:target){route = .to}
            }.padding(.horizontal,16).padding(.top,7)
            AccountCard(sheet:true) {
                VStack(alignment:.leading,spacing:6) {
                    Text("A tradução é processada no dispositivo pelo sistema iOS. O Pixel ainda não possui sincronização nem criptografia de ponta a ponta. As traduções podem conter informações incorretas.")
                        .font(.system(size:13)).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
                    Button("Saiba mais"){more=true}.font(.system(size:13,weight:.semibold)).foregroundStyle(accent)
                }.padding(16)
            }.padding(.horizontal,16)
            if busy {
                ProgressView("Traduzindo…").tint(accent).padding(7)
            } else {
                AccountPrimaryButton(title:"Traduzir"){begin()}.padding(.horizontal,16)
            }
            Spacer(minLength:0)
        }.padding(.top,15).background(accountSheetBackground)
            .presentationDetents([.height(385),.large]).pixelBottomSheetLayout([.height(385),.large], radius: 36, grabber: false).presentationCornerRadius(36).presentationDragIndicator(.hidden)
            .onAppear{source=PixelTranslationLanguage.detected(in:text)}
            .sheet(item:$route){value in
                PixelTranslationLanguagePicker(title:value.rawValue,selected:value == .from ? source:target){language in
                    if value == .from {source=language}else{target=language}
                }
            }
            .translationTask(configuration){session in
                do {
                    let result=try await session.translate(text)
                    guard !Task.isCancelled else{return}
                    onResult(result.targetText,target.short)
                    busy=false;dismiss()
                } catch {
                    guard !Task.isCancelled else{return}
                    busy=false;translationFailed=true;configuration=nil
                }
            }
            .alert("Não foi possível traduzir",isPresented:$translationFailed){Button("OK",role:.cancel){}}message:{Text("Este idioma ou combinação pode não estar disponível no iPhone. Verifique os idiomas e tente novamente.")}
            .alert("Mesmo idioma",isPresented:$sameLanguage){Button("OK",role:.cancel){}}message:{Text("Selecione um idioma de destino diferente do idioma de origem.")}
            .alert("Sobre a tradução",isPresented:$more){Button("OK",role:.cancel){}}message:{Text("O sistema pode solicitar o download dos idiomas escolhidos. Nenhuma mensagem é enviada pelo servidor do Pixel.")}
    }
    private func languageButton(label:String,language:PixelTranslationLanguage,action:@escaping()->Void)->some View{
        VStack(spacing:12) {
            Text(label).font(.system(size:13)).foregroundStyle(pixelMuted)
            Button(action:action){
                Text(language.short).font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth:.infinity).frame(height:48).background(accountSheetCard,in:Capsule())
            }.buttonStyle(.plain).disabled(busy).accessibilityLabel(label+": "+language.label)
        }.frame(maxWidth:.infinity)
    }
    private func begin() {
        guard !busy,!text.isEmpty else{return}
        guard source.id != target.id else{sameLanguage=true;return}
        busy=true
        configuration=TranslationSession.Configuration(source:Locale.Language(identifier:source.id),target:Locale.Language(identifier:target.id))
    }
}
#endif
