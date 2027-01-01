import SwiftUI

// One textual recado source for profile, editor and preview. Migrate once
// from the old independent AppStorage field without changing existing expiry.
@MainActor func migrateProfileRecado(_ model:PixelStore) {
    let defaults=UserDefaults.standard
    guard !defaults.bool(forKey:"pixel.profile.recado.migrated") else{return}
    if let old=defaults.string(forKey:"pixel.profile.mood"),!old.isEmpty {
        model.profile.bio=old
    }else if model.profile.bio=="Disponível" {
        model.profile.bio=""
    }
    defaults.set(true,forKey:"pixel.profile.recado.migrated")
}
struct AccountMoodSheet: View {
    @Environment(\.accessibilityReduceMotion) private var emojiReduceMotion
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.profile.mood.emoji") private var savedEmoji=""
    @AppStorage("pixel.profile.mood.duration") private var savedDuration="1 dia"
    @AppStorage("pixel.profile.mood.expiry") private var expiry:Double=0
    @AppStorage("pixel.privacy.Recado") private var savedAudience="Meus contatos"
    @AppStorage("pixel.privacy.Recado.ids") private var savedExcluded=Data()
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @State private var draft=""
    @State private var emoji=""
    @State private var duration="1 dia"
    @State private var audience="Meus contatos"
    @State private var excluded=Set<UUID>()
    @State private var customDate=Date().addingTimeInterval(86400)
    @State private var dateSheet=false
    @State private var peopleSheet=false
    @State private var emojiSheet=false
    @State private var loaded=false
    @FocusState private var editing:Bool
    private let suggestions=[("😴","Dormindo"),("🙄","Affs juro"),("🌙","Ausente, deixe uma mensagem"),("💼","No trabalho"),("✈️","Viajando"),("💪","Na academia")]
    private let durations=["1 hora","8 horas","1 dia","2 dias","1 semana"]
    private let audiences=["Todos","Meus contatos","Meus contatos, exceto…","Ninguém"]
    private var canSave:Bool { !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !model.profile.bio.isEmpty }
    var body: some View {
        VStack(spacing:0) {
            AccountHeader(title:"Recado",left:.close,leftLabel:"Cancelar",action:{dismiss()}) {
                Button { save() } label: {
                    AccountGlyph(icon:.check,color:.black,size:25).frame(width:44,height:44)
                        .background(canSave ? pixelGreen:pixelSurface(0.35),in:Circle())
                        .overlay { Circle().strokeBorder(pixelInk.opacity(0.15),lineWidth:0.7) }
                }.buttonStyle(.plain).disabled(!canSave).accessibilityLabel("Concluir")
            }.padding(.top,16)
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    HStack(spacing:10) {
                        Button { editing=false;withAnimation(emojiReduceMotion ? nil : .easeInOut(duration:0.22)){emojiSheet=true} } label: {
                            Group{
                                if emoji.isEmpty{
                                    Image(systemName:"face.smiling.fill").font(.system(size:22)).foregroundStyle(pixelGreen)
                                }else{Text(emoji).font(.system(size:20))}
                            }.frame(width:40,height:40).background(pixelSurface(0.26),in:Circle()).frame(width:44,height:44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Escolher emoji")
                        TextField("O que você está fazendo?",text:$draft,prompt:Text("O que você está fazendo?").foregroundColor(pixelMuted)).font(.system(size:17)).tint(pixelGreen).foregroundStyle(pixelInk).focused($editing)
                            .onChange(of:draft){_,value in if value.count>120 {draft=String(value.prefix(120))}}
                        if !draft.isEmpty || !emoji.isEmpty {
                            Button { draft="";emoji="" } label: {
                                Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)
                                    .frame(width:28,height:44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("Limpar texto e emoji")
                        }
                    }.padding(.horizontal,8).frame(height:53).background(accountSheetCard,in:Capsule())
                    ViewThatFits(in:.horizontal){
                        HStack(spacing:8){durationMenu;audienceMenu}.fixedSize(horizontal:true,vertical:false)
                        VStack(alignment:.leading,spacing:8){durationMenu;audienceMenu}
                    }.padding(.top,13)
                    AccountSectionLabel(title:"Sugestões").padding(.top,24)
                    AccountCard(sheet:true) {
                        ForEach(Array(suggestions.enumerated()),id:\.offset){ index,suggestion in
                            let isSelected=draft==suggestion.1 && emoji==suggestion.0
                            Button { emoji=suggestion.0;draft=suggestion.1;editing=false } label:{
                                HStack(spacing:24){
                                    Text(suggestion.0).font(.system(size:20)).frame(width:28)
                                    Text(suggestion.1).font(.body).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:0)
                                    if isSelected{
                                        AccountGlyph(icon:.check,color:pixelGreen,size:19)
                                            .frame(width:20,height:22).accessibilityHidden(true)
                                    }
                                }
                                .foregroundStyle(pixelInk).padding(.horizontal,16).padding(.vertical,7).frame(minHeight:44.5).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(isSelected ? .isSelected:[])
                            if index<suggestions.count-1 { AccountDivider() }
                        }
                    }
                }.padding(.horizontal,16).padding(.top,8)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            previewPanel
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(38)
            .onAppear {
                guard !loaded else{return};loaded=true
                migrateProfileRecado(model)
                let active=expiry==0 || expiry>Date().timeIntervalSince1970
                draft=active ? model.profile.bio:"";emoji=active && !draft.isEmpty ? savedEmoji:"";duration=savedDuration;audience=savedAudience
                excluded=Set(((try? JSONDecoder().decode([String:[UUID]].self,from:savedExcluded)) ?? [:])["Meus contatos, exceto…"] ?? [])
                if expiry>Date().timeIntervalSince1970 {customDate=Date(timeIntervalSince1970:expiry)}
            }
            .sheet(isPresented:$dateSheet) {
                VStack(spacing:22) {
                    AccountHeader(title:"Duração personalizada",left:.close,action:{dateSheet=false}) {
                        AccountCircleButton(icon:.check,label:"Concluir",tint:pixelGreen,foreground:pixelAccentActionIconInk){duration="Personalizada";dateSheet=false}
                    }.padding(.top,12)
                    DatePicker("Até",selection:$customDate,in:Date()...,displayedComponents:[.date,.hourAndMinute]).datePickerStyle(.graphical).tint(pixelGreen).padding(16)
                    Spacer(minLength:0)
                }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38)
            }
            .sheet(isPresented:$peopleSheet) {
                PrivacyPeoplePicker(title:"Meus contatos, exceto…",initial:excluded,included:false){ids in excluded=ids;audience="Meus contatos, exceto…"}
            }
            .overlay {
                if emojiSheet {
                    PixelEmojiInlineOverlay(current: emoji, onClose: { withAnimation(emojiReduceMotion ? nil : .easeInOut(duration:0.22)) { emojiSheet=false } }) { value in emoji=value }
                        .transition(.move(edge:.bottom))
                }
            }
    }
    private var durationMenu:some View {
        Menu {
            ForEach(durations,id:\.self){ choice in Button { duration=choice } label:{menuTitle(choice,selected:duration==choice)} }
            Divider()
            Button { editing=false;dateSheet=true } label:{menuTitle("Personalizada",selected:duration=="Personalizada")}
        } label: { pill(icon:"clock",text:duration) }
    }
    private var audienceMenu:some View {
        Menu {
            ForEach(audiences,id:\.self){ choice in Button {
                if choice=="Meus contatos, exceto…" {editing=false;peopleSheet=true} else {audience=choice}
            } label:{menuTitle(choice,selected:audience==choice)} }
        } label: { pill(icon:"person",text:audience) }
    }
    private func menuTitle(_ text:String,selected:Bool)->some View {
        Label { Text(text) } icon:{ if selected { Image(systemName:"checkmark") } }
    }
    private func pill(icon:String,text:String)->some View {
        HStack(spacing:6){Image(systemName:icon).font(.system(size:15,weight:.medium));Text(text).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true);Image(systemName:"chevron.down").font(.system(size:14,weight:.semibold))}
            .foregroundStyle(pixelInk).padding(.horizontal,10).padding(.vertical,5).frame(minHeight:32).background(accountSheetCard,in:Capsule()).overlay{Capsule().strokeBorder(pixelInk.opacity(0.12),lineWidth:1)}.frame(minHeight:44).contentShape(Rectangle())
    }
    private var previewPanel:some View {
        VStack(alignment:.leading,spacing:18){
            Text("Prévia").font(.system(size:17,weight:.semibold))
                .foregroundStyle(pixelMuted).padding(.leading,20)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing:0){
                HStack(spacing:8){
                    Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,
                           size:36,photoJPEG:model.profile.photoJPEG)
                    VStack(alignment:.leading,spacing:2){
                        Text(model.profile.name).font(.system(size:13,weight:.semibold))
                            .foregroundStyle(pixelInk).lineLimit(1)
                        Text("Como as pessoas veem seu recado nas conversas")
                            .font(.system(size:12.5)).foregroundStyle(pixelMuted).lineLimit(1)
                    }
                    Spacer(minLength:0)
                }
                .padding(.leading,30).padding(.trailing,12)
                .frame(height:46).frame(maxWidth:.infinity,alignment:.leading)
                .background(accountSheetCard)
                ZStack(alignment:.topLeading){
                    MoodPreviewDoodle()
                    if !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{
                        HStack(alignment:.top,spacing:6){
                            if !emoji.isEmpty{Text(emoji).font(.system(size:17))}
                            Text(draft).font(.system(size:16)).foregroundStyle(pixelInk)
                                .lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .padding(.horizontal,13).padding(.vertical,7)
                        .background(accountSheetCard,in:RoundedRectangle(cornerRadius:19,style:.continuous))
                        .overlay{RoundedRectangle(cornerRadius:19,style:.continuous).strokeBorder(pixelInk.opacity(0.11),lineWidth:1)}
                        .padding(.leading,12).padding(.top,2).padding(.trailing,16)
                    }
                }.frame(height:74)
            }
            .clipShape(RoundedRectangle(cornerRadius:15,style:.continuous))
            .overlay{RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(pixelInk.opacity(0.14),lineWidth:1)}
            .accessibilityElement(children:.combine)
        }
        .padding(.horizontal,16).padding(.top,13).padding(.bottom,8)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:27,topTrailingRadius:27))
        .overlay {
            UnevenRoundedRectangle(topLeadingRadius:27,topTrailingRadius:27)
                .strokeBorder(pixelInk.opacity(0.1),lineWidth:1)
                .mask(alignment:.top){VStack(spacing:0){Rectangle();Color.clear.frame(height:2)}}
                .allowsHitTesting(false)
        }
    }
    private func save() {
        guard canSave else{return}
        let clean=draft.trimmingCharacters(in:.whitespacesAndNewlines)
        model.profile.bio=clean;savedEmoji=clean.isEmpty ? "":emoji;savedDuration=duration;savedAudience=audience
        let hours=["1 hora":1.0,"8 horas":8,"1 dia":24,"2 dias":48,"1 semana":168]
        expiry=clean.isEmpty ? 0:(duration=="Personalizada" ? max(customDate,Date()):Date().addingTimeInterval((hours[duration] ?? 24)*3600)).timeIntervalSince1970
        var data=(try? JSONDecoder().decode([String:[UUID]].self,from:savedExcluded)) ?? [:]
        data["Meus contatos, exceto…"]=Array(excluded)
        if let encoded=try? JSONEncoder().encode(data){savedExcluded=encoded}
        dismiss()
    }
}

// A low-contrast, original line-art chat wallpaper used only by the preview.
private struct MoodPreviewDoodle:View{
    private let icons=["moon.stars","sparkles","popcorn","airplane","balloon","leaf","music.note","star","basketball","globe.americas","paperplane","heart","gift","cup.and.saucer","cloud","face.smiling","headphones","lightbulb","bicycle","sun.max","paintpalette","camera","book","bolt","message","paperclip","tortoise","gamecontroller"]
    var body:some View{
        Canvas{context,size in
            context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(pixelSurface(0.075)))
            var index=0
            for y in stride(from:-7.0,to:Double(size.height)+24,by:29){
                for x in stride(from:-5.0,to:Double(size.width)+20,by:32){
                    let n=index;index+=1
                    let point=CGPoint(x:CGFloat(x)+CGFloat((n%3)*3),y:CGFloat(y)+CGFloat((n%4)*3))
                    var copy=context
                    copy.translateBy(x:point.x,y:point.y)
                    copy.rotate(by:.degrees(Double([15,-20,25,-9,0][n%5])))
                    let symbol=icons[n%icons.count]
                    let text=Text(Image(systemName:symbol)).font(.system(size:CGFloat([24,19,27,18,22][n%5]),weight:.ultraLight)).foregroundColor(pixelInk.opacity(0.13))
                    copy.draw(text,at:.zero)
                    let dot=Path(ellipseIn:CGRect(x:13,y:8,width:3,height:3))
                    copy.stroke(dot,with:.color(.white.opacity(0.10)),lineWidth:0.7)
                }
            }
        }.accessibilityHidden(true)
    }
}
