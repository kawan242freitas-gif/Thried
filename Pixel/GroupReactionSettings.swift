import SwiftUI

// The same six slots shown in the conversation reaction bar. The local
// replacement helper keeps all six values unique, including after a swap.
enum GroupReactionDefaults {
    static let emojis=["👍","❤️","😂","😮","😢","🙏"]
    static func fromGlobalStorage(_ value:String)->[String]{normalized(value.split(separator:"\n").map(String.init))}
    static func normalized(_ stored:[String]?) -> [String] {
        guard let stored,stored.count==6,Set(stored).count==6,
              stored.allSatisfy({!$0.isEmpty}) else{return emojis}
        return stored
    }
    static func replacing(_ value:String,at slot:Int,in current:[String])->[String]{
        var result=normalized(current)
        guard result.indices.contains(slot),!value.isEmpty else{return result}
        if let index=result.firstIndex(of:value){result.swapAt(slot,index)}
        else{result[slot]=value}
        return result
    }
}

private enum GroupReactionSheetRoute:Identifiable {
    case introduction(Int),picker(Int)
    var id:String {
        switch self {
        case .introduction(let slot):return "intro-\(slot)"
        case .picker(let slot):return "picker-\(slot)"
        }
    }
}

struct GroupReactionsView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.demo.reactionIntroSeen") private var introSeen=false
    @AppStorage("pixel.reaction.defaults.v1") private var globalReactions=""
    let id:UUID
    @State private var modal:GroupReactionSheetRoute?
    @State private var pendingPicker:Int?
    @State private var confirmReset=false
    private var chat:Conversation?{model.chat(id)}
    private var reactions:[String]{GroupReactionDefaults.normalized(chat?.groupPreferences?.defaultReactions ?? GroupReactionDefaults.fromGlobalStorage(globalReactions))}
    var body:some View {
        AccountPage("Reações padrão",right:{EmptyView()}){
            VStack(spacing:21){
                VStack(spacing:6){
                    Text(chat?.title ?? "Grupo")
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                    Text("Reações padrão desta conversa")
                        .font(.subheadline).foregroundStyle(pixelMuted)
                }.frame(maxWidth:.infinity).padding(.vertical,9)
                reactionPreview
                AccountNote(text:"As reações padrão aparecem quando você mantém uma mensagem pressionada. Toque em qualquer emoji para alterar a posição.",centered:true)
                AccountCard{
                    Button {
                        // The explainer is still accessible after the first use.
                        modal = .introduction(0)
                    }label:{
                        AccountRow(title:"Personalizar reações",icon:.heart,subtitle:"Personalização local",color:accent)
                    }.buttonStyle(.plain)
                }
                if reactions != GroupReactionDefaults.emojis {
                    AccountCard{
                        Button(role:.destructive){confirmReset=true}label:{
                            AccountRow(title:"Restaurar reações padrão",arrow:false,color:Color(red:1,green:0.34,blue:0.40))
                        }.buttonStyle(.plain)
                    }
                }
                AccountNote(text:"Preferência local do Pixel.",centered:true)
            }
        }
        .pixelBottomSheet(item:$modal,onDismiss:{
            if let slot=pendingPicker{
                pendingPicker=nil
                DispatchQueue.main.async{modal = .picker(slot)}
            }
        }){item in
            switch item{
            case .introduction(let slot):
                GroupReactionIntroSheet{
                    introSeen=true
                    pendingPicker=slot
                    modal=nil
                }
            case .picker(let slot):
                GroupReactionEmojiPicker(current:reactions[slot]){value in
                    update(GroupReactionDefaults.replacing(value,at:slot,in:reactions))
                    modal=nil
                }
            }
        }
        .confirmationDialog("Restaurar reações padrão?",isPresented:$confirmReset,titleVisibility:.visible){
            Button("Restaurar",role:.destructive){update(GroupReactionDefaults.emojis)}
            Button("Cancelar",role:.cancel){}
        }message:{Text("As seis reações iniciais serão restauradas somente neste grupo.")}
    }
    private var reactionPreview:some View{
        ViewThatFits(in:.horizontal){
            HStack(spacing:0){
                ForEach(reactions.indices,id:\.self){slot in reactionButton(slot)}
            }.fixedSize(horizontal:true,vertical:false)
                .padding(.horizontal,5).padding(.vertical,2)
                .pixelGlass(Capsule())
            VStack(spacing:0){
                HStack(spacing:0){
                    ForEach(0..<3,id:\.self){slot in reactionButton(slot)}
                }
                HStack(spacing:0){
                    ForEach(3..<6,id:\.self){slot in reactionButton(slot)}
                }
            }.padding(7).pixelGlass(RoundedRectangle(cornerRadius:27))
        }
        .frame(maxWidth:.infinity)
    }
    private func reactionButton(_ slot:Int)->some View{
        Button{
            if introSeen{modal = .picker(slot)}
            else{modal = .introduction(slot)}
        }label:{
            Text(reactions[slot]).font(.system(size:28))
                .frame(width:44,height:48)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
         .accessibilityLabel("Alterar reação \(slot+1): \(reactions[slot])")
    }
    private func update(_ reactions:[String]){
        guard chat != nil else{return}
        var preferences=chat?.groupPreferences ?? DemoGroupPreferences()
        preferences.defaultReactions=reactions
        model.setGroupPreferences(id,preferences)
    }
}

// MARK: - Reaction customization explainer
private struct GroupReactionIntroIllustration:View {
    var body:some View{
        Canvas{context,size in
            var g=context
            let scale=min(size.width/240,size.height/145)
            g.translateBy(x:(size.width-240*scale)/2,y:(size.height-145*scale)/2)
            g.scaleBy(x:scale,y:scale)
            let dark=Color(red:0.03,green:0.24,blue:0.15)
            let light=Color(red:0.71,green:0.99,blue:0.69)
            let bright=Color(red:0.20,green:0.82,blue:0.43)
            g.fill(Path(ellipseIn:CGRect(x:49,y:18,width:145,height:111)),with:.color(bright.opacity(0.18)))
            var left=g
            left.translateBy(x:82,y:73)
            left.rotate(by:.degrees(-16))
            let leftCard=Path(roundedRect:CGRect(x:-49,y:-48,width:98,height:96),cornerRadius:23)
            left.fill(leftCard,with:.color(light))
            left.stroke(leftCard,with:.color(dark.opacity(0.65)),lineWidth:1.2)
            var fire=Path()
            fire.move(to:CGPoint(x:0,y:-34))
            fire.addCurve(to:CGPoint(x:31,y:10),control1:CGPoint(x:4,y:-10),control2:CGPoint(x:34,y:-11))
            fire.addCurve(to:CGPoint(x:0,y:36),control1:CGPoint(x:30,y:27),control2:CGPoint(x:17,y:36))
            fire.addCurve(to:CGPoint(x:-30,y:12),control1:CGPoint(x:-19,y:36),control2:CGPoint(x:-31,y:27))
            fire.addCurve(to:CGPoint(x:-13,y:-15),control1:CGPoint(x:-30,y:2),control2:CGPoint(x:-20,y:-9))
            fire.addCurve(to:CGPoint(x:-7,y:4),control1:CGPoint(x:-15,y:-6),control2:CGPoint(x:-11,y:0))
            fire.addCurve(to:CGPoint(x:0,y:-34),control1:CGPoint(x:4,y:-7),control2:CGPoint(x:-3,y:-25))
            fire.closeSubpath()
            left.fill(fire,with:.color(dark))
            var inner=Path()
            inner.move(to:CGPoint(x:0,y:8))
            inner.addQuadCurve(to:CGPoint(x:11,y:24),control:CGPoint(x:15,y:21))
            inner.addQuadCurve(to:CGPoint(x:-11,y:24),control:CGPoint(x:0,y:35))
            inner.addQuadCurve(to:CGPoint(x:0,y:8),control:CGPoint(x:-13,y:14))
            inner.closeSubpath()
            left.fill(inner,with:.color(bright))
            var right=g
            right.translateBy(x:158,y:74)
            right.rotate(by:.degrees(15))
            let rightCard=Path(roundedRect:CGRect(x:-46,y:-43,width:92,height:92),cornerRadius:22)
            right.fill(rightCard,with:.color(bright))
            right.stroke(rightCard,with:.color(light.opacity(0.8)),lineWidth:1.2)
            var heart=Path()
            heart.move(to:CGPoint(x:0,y:28))
            heart.addCurve(to:CGPoint(x:-33,y:-8),control1:CGPoint(x:-12,y:16),control2:CGPoint(x:-35,y:0))
            heart.addCurve(to:CGPoint(x:0,y:-13),control1:CGPoint(x:-35,y:-32),control2:CGPoint(x:-11,y:-35))
            heart.addCurve(to:CGPoint(x:33,y:-8),control1:CGPoint(x:11,y:-35),control2:CGPoint(x:35,y:-32))
            heart.addCurve(to:CGPoint(x:0,y:28),control1:CGPoint(x:35,y:0),control2:CGPoint(x:12,y:16))
            heart.closeSubpath()
            right.fill(heart,with:.color(dark))
            for (x,y,r) in [(20.0,35.0,3.0),(219.0,101.0,3.0),(206.0,26.0,2.8),(31.0,120.0,2.4)]{
                g.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)),with:.color(light))
            }
            for (x,y) in [(22.0,84.0),(219.0,50.0)]{
                var star=Path()
                star.move(to:CGPoint(x:x-5,y:y));star.addLine(to:CGPoint(x:x+5,y:y))
                star.move(to:CGPoint(x:x,y:y-5));star.addLine(to:CGPoint(x:x,y:y+5))
                g.stroke(star,with:.color(bright),style:StrokeStyle(lineWidth:2,lineCap:.round))
            }
        }
        .frame(height:145)
        .accessibilityHidden(true)
    }
}
private struct GroupReactionIntroSheet:View{
    @Environment(\.dismiss) private var dismiss
    var onContinue:()->Void
    var body:some View{
        VStack(spacing:3){
            AccountHeader(title:"Reações padrão",left:nil,action:{}) {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,16)
            ScrollView{
                VStack(spacing:15){
                    GroupReactionIntroIllustration()
                    Text("Personalize suas reações padrão")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                    Text("Escolha seus emojis favoritos para reagir de um jeito que combina com você.")
                        .font(.body).multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                    Text("As escolhas são salvas localmente neste dispositivo.")
                        .font(.footnote).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                }.padding(.horizontal,24).padding(.bottom,12)
            }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            AccountPrimaryButton(title:"OK",action:onContinue)
                .padding(.horizontal,20).padding(.bottom,18).padding(.top,7)
        }
        .background(accountSheetBackground)
        .presentationDetents([.height(430),.large]).pixelBottomSheetLayout([.height(430),.large], grabber: false)
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - Accessible, local emoji picker
private struct GroupEmojiChoice:Identifiable,Hashable{
    var glyph:String
    var terms:String
    var id:String{glyph}
    var label:String{terms.components(separatedBy:",").first ?? glyph}
}
private struct GroupEmojiCategory:Identifiable{
    var id:String
    var title:String
    var symbol:String
    var items:[GroupEmojiChoice]
}
private func emojiItems(_ entries:[String])->[GroupEmojiChoice]{
    entries.compactMap{entry in
        let parts=entry.split(separator:"|",maxSplits:1).map(String.init)
        guard parts.count==2 else{return nil}
        return GroupEmojiChoice(glyph:parts[0],terms:parts[1])
    }
}
private let groupEmojiCategories:[GroupEmojiCategory]=[
    .init(id:"faces",title:"Smileys e pessoas",symbol:"face.smiling",items:emojiItems([
        "😀|sorriso,alegre,feliz","😃|sorridente,feliz","😄|sorriso,alegria","😁|sorriso,dentes","😆|risada,rir","😅|risada,alívio",
        "😂|chorando de rir,risada,kkk","🤣|rolando de rir,risada","🙂|sorriso leve","🙃|invertido,ironia","😉|piscadela","😊|feliz,corado",
        "😇|anjo,auréola","🥰|apaixonado,amor","😍|olhos de coração,amor","🤩|estrela,encantado","😘|beijo","😗|beijo",
        "😙|beijo,sorriso","😚|beijo,carinho","😋|delicioso,fome","😛|língua","😜|piscadela,língua","🤪|maluco",
        "😝|língua,sorriso","🤑|dinheiro","🤗|abraço","🤭|risada,tímido","🫢|surpresa,mão","🫣|vergonha","🤫|silêncio","🤔|pensando,dúvida",
        "🫡|saudação,respeito","🤐|boca fechada","🤨|sobrancelha,dúvida","😐|neutro","😑|sem expressão","😶|sem boca",
        "😏|sorriso irônico","😒|insatisfeito","🙄|revirando os olhos,affs","😬|careta","🤥|mentira","😌|alívio",
        "😔|triste","😪|sono","🤤|baba","😴|dormindo,sono","😷|máscara","🤒|doente","🤕|machucado",
        "🤢|enjoado","🤮|vômito","🥵|calor","🥶|frio","🥴|tonto","😵|confuso","🤯|cabeça explodindo",
        "🤠|cowboy","🥳|festa,comemorar","🥸|disfarce","😎|óculos escuros","🤓|nerd","🧐|monóculo",
        "😕|confuso,triste","🫤|incerto","😟|preocupado","🙁|triste","☹️|triste","😮|surpreso,espanto",
        "😯|surpreso","😲|chocado","😳|vergonha","🥺|implorando","🥹|segurando lágrimas","😦|espanto",
        "😧|angústia","😨|medo","😰|ansiedade","😥|triste,suor","😢|choro,tristeza","😭|chorando,muito,triste","😱|grito,medo",
        "😖|frustração","😣|esforço","😞|decepção","😓|suor,cansaço","😩|cansado","😫|exausto","😤|bufando,raiva",
        "😡|raiva,bravo","😠|bravo","🤬|xingamento","😈|diabinho","💀|caveira","🤡|palhaço","👻|fantasma","👽|alien"
    ])),
    .init(id:"hands",title:"Gestos e mãos",symbol:"hand.raised",items:emojiItems([
        "👍|curtir,legal,gostei,positivo,joinha","👎|não gostei,negativo","👏|palmas,aplauso,parabéns","🙌|celebração,comemorar","🙏|oração,agradecer,por favor","🤝|acordo,aperto de mãos",
        "👋|olá,tchau","🤚|mão levantada","🖐️|mão aberta","✋|pare,mão","🖖|saudação","👌|ok,perfeito","🤌|gesto italiano","🤏|pequeno",
        "✌️|paz,vitória","🤞|sorte,dedos cruzados","🫰|coração de dedos","🤟|amor,gesto","🤘|rock","🤙|ligar,joia","👈|esquerda","👉|direita",
        "👆|acima","👇|abaixo","☝️|apontar","🫵|você","✊|punho","👊|soquinho","🤛|punho esquerda","🤜|punho direita",
        "👐|mãos abertas","🤲|mãos,receber","🫶|coração,mãos,amor","💪|força,músculos","👀|olhos,olhar","🫂|abraço"
    ])),
    .init(id:"animals",title:"Animais e natureza",symbol:"leaf",items:emojiItems([
        "🐶|cachorro,cão","🐱|gato","🐭|rato","🐹|hamster","🐰|coelho","🦊|raposa","🐻|urso","🐼|panda","🐨|coala","🐯|tigre",
        "🦁|leão","🐮|vaca","🐷|porco","🐸|sapo","🐵|macaco","🐔|galinha","🐧|pinguim","🐦|pássaro","🦋|borboleta","🐝|abelha",
        "🐢|tartaruga","🐬|golfinho","🦈|tubarão","🐙|polvo","🌵|cacto","🌴|palmeira","🌱|planta","🌿|folha","🍀|sorte,trevo","🌷|tulipa",
        "🌹|rosa,amor","🌻|girassol","🌸|flor","🌈|arco-íris","☀️|sol","🌙|lua","⭐|estrela","✨|brilho,estrela","🌧️|chuva","❄️|neve","🔥|fogo,chama,quente"
    ])),
    .init(id:"food",title:"Comida e bebida",symbol:"fork.knife",items:emojiItems([
        "🍎|maçã","🍌|banana","🍓|morango","🍇|uva","🍉|melancia","🍍|abacaxi","🥑|abacate","🍒|cereja","🥕|cenoura",
        "🍔|hambúrguer","🍟|batata frita","🍕|pizza","🌭|cachorro quente","🥪|sanduíche","🍜|macarrão","🍝|massa","🍣|sushi","🍚|arroz",
        "🍰|bolo","🎂|aniversário,bolo","🍫|chocolate","🍪|biscoito","🍿|pipoca","🍦|sorvete","☕|café","🧃|suco","🥤|refrigerante","🍵|chá","🥂|brinde"
    ])),
    .init(id:"activities",title:"Atividades",symbol:"sportscourt",items:emojiItems([
        "⚽|futebol","🏀|basquete","🏐|vôlei","🎾|tênis","🏆|troféu,campeão","🥇|medalha,primeiro","🎮|videogame,jogo","🎯|alvo","🎨|arte,pintura",
        "🎸|guitarra,música","🎵|música","🎧|fones,música","🎬|filme,cinema","📚|livros,estudo","🎁|presente","🎉|festa,parabéns","🎊|confete","🎈|balão"
    ])),
    .init(id:"travel",title:"Viagens e lugares",symbol:"airplane",items:emojiItems([
        "🚗|carro","🚕|táxi","🚌|ônibus","🚎|ônibus","🚲|bicicleta","🛵|moto","🚆|trem","✈️|avião,viagem","🚀|foguete","🚢|navio",
        "🏠|casa","🏢|escritório","🏫|escola","🏖️|praia","🏝️|ilha","🏔️|montanha","🏕️|acampamento","🗺️|mapa","🌍|mundo,terra"
    ])),
    .init(id:"objects",title:"Objetos",symbol:"lightbulb",items:emojiItems([
        "💡|ideia,lâmpada","📱|celular","💻|computador","📷|câmera","📸|foto","📞|telefone","⌚|relógio","🔋|bateria","🔑|chave","🔒|cadeado,segurança",
        "🔔|sino,aviso","💬|mensagem","📩|envelope","📌|fixar","📎|clipe","📝|nota","📅|agenda,calendário","💰|dinheiro","👑|coroa","💎|diamante","🎀|laço"
    ])),
    .init(id:"symbols",title:"Símbolos",symbol:"heart",items:emojiItems([
        "❤️|coração,amor,vermelho","🧡|coração,laranja","💛|coração,amarelo","💚|coração,verde","💙|coração,azul","💜|coração,roxo",
        "🤎|coração,marrom","🖤|coração,preto","🤍|coração,branco","🩷|coração,rosa","🩵|coração,azul claro","🩶|coração,cinza","💔|coração partido,triste",
        "❤️‍🔥|coração em chamas,paixão","💕|dois corações,amor","💖|coração brilhante","💯|cem,perfeito","✅|correto,aprovado,sim","❌|erro,não","⚠️|aviso,atenção",
        "❗|exclamação","❓|pergunta","🔴|círculo vermelho","🟢|círculo verde","🔵|círculo azul","♻️|reciclar","♾️|infinito"
    ])),
    .init(id:"flags",title:"Bandeiras",symbol:"flag",items:emojiItems([
        "🇧🇷|brasil,bandeira","🇵🇹|portugal,bandeira","🇦🇷|argentina,bandeira","🇺🇸|estados unidos,bandeira","🇪🇸|espanha,bandeira","🇫🇷|frança,bandeira",
        "🇮🇹|itália,bandeira","🇬🇧|reino unido,bandeira","🇯🇵|japão,bandeira","🇨🇦|canadá,bandeira","🇲🇽|méxico,bandeira","🏳️|bandeira branca,paz","🏁|corrida,bandeira"
    ]))
]
private struct GroupReactionEmojiPicker:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("pixel.demo.reactionRecent.v1") private var savedRecent=""
    let current:String
    var onChoose:(String)->Void
    @State private var search=""
    @State private var currentCategory="recent"
    private let grid=[GridItem(.adaptive(minimum:44,maximum:52),spacing:3)]
    private var all:[GroupEmojiChoice]{groupEmojiCategories.flatMap(\.items)}
    private var frequent:[GroupEmojiChoice]{
        let saved=savedRecent.split(separator:"\n").map(String.init)
        let defaults=GroupReactionDefaults.emojis+["🥰","🔥","👏","💯","🎉","🫶"]
        var seen=Set<String>()
        return (saved+defaults).filter{seen.insert($0).inserted}.prefix(16).compactMap{glyph in
            all.first{$0.glyph==glyph}
        }
    }
    private var filtered:[GroupEmojiChoice]{
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else{return []}
        return all.filter{$0.glyph.contains(q) || $0.terms.range(of:q,options:[.caseInsensitive,.diacriticInsensitive]) != nil}
    }
    var body:some View {
        VStack(spacing:0){
            AccountHeader(title:"Escolher reação",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}
                .padding(.top,13)
            PixelSearchField(text:$search,placeholder:"Buscar emoji",glass:true)
                .padding(.horizontal,16).padding(.bottom,10)
            ScrollViewReader{reader in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:17){
                        if search.isEmpty {
                            section("Usados com frequência",items:frequent).id("recent")
                            ForEach(groupEmojiCategories){category in
                                section(category.title,items:category.items).id(category.id)
                            }
                        }else if filtered.isEmpty {
                            ContentUnavailableView.search(text:search)
                        }else{
                            section("Resultados",items:filtered)
                        }
                    }.padding(.horizontal,14).padding(.vertical,10)
                }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                if search.isEmpty {
                    HStack(spacing:0){
                        ScrollView(.horizontal) {
                            HStack(spacing:0){
                                categoryButton("recent",title:"Usados com frequência",icon:"clock"){go(to:"recent",reader:reader)}
                                ForEach(groupEmojiCategories){category in
                                    categoryButton(category.id,title:category.title,icon:category.symbol){go(to:category.id,reader:reader)}
                                }
                            }.padding(.horizontal,8)
                        }.scrollIndicators(.hidden)
                    }
                    .background(.ultraThinMaterial)
                }
            }
        }
        .background(accountSheetBackground)
        .presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large], grabber: true)
        .presentationCornerRadius(38)
        .presentationDragIndicator(.visible)
    }
    private func section(_ title:String,items:[GroupEmojiChoice])->some View{
        VStack(alignment:.leading,spacing:7){
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(pixelMuted).padding(.leading,5)
            LazyVGrid(columns:grid,alignment:.leading,spacing:4){
                ForEach(items){item in
                    Button{choose(item)}label:{
                        Text(item.glyph)
                            .font(.system(size:29))
                            .frame(maxWidth:.infinity)
                            .frame(height:44)
                            .background(item.glyph==current ? accent.opacity(0.2):Color.clear,in:RoundedRectangle(cornerRadius:12))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityLabel(item.label)
                    .accessibilityAddTraits(item.glyph==current ? .isSelected:[])
                }
            }
        }
    }
    private func categoryButton(_ id:String,title:String,icon:String,action:@escaping()->Void)->some View{
        Button(action:action){
            Image(systemName:icon).font(.system(size:19,weight:.medium))
                .foregroundStyle(currentCategory==id ? accent:pixelMuted)
                .frame(width:44,height:48)
                .background(currentCategory==id ? .white.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:12))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(currentCategory==id ? .isSelected:[])
    }
    private func go(to id:String,reader:ScrollViewProxy){
        currentCategory=id
        withAnimation(reduceMotion ? nil:.snappy){reader.scrollTo(id,anchor:.top)}
    }
    private func choose(_ item:GroupEmojiChoice){
        let other=savedRecent.split(separator:"\n").map(String.init).filter{$0 != item.glyph}
        savedRecent=([item.glyph]+other).prefix(16).joined(separator:"\n")
        onChoose(item.glyph)
    }
}

// MARK: - Per-conversation photo preference
struct PixelConversationSavePhotosSheet:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.chats.savePhotos") private var globalSavePhotos=false
    let id:UUID
    private var current:String{model.chat(id)?.savePhotosPreference ?? "Padrão"}
    private var options:[(value:String,label:String)]{
        [("Padrão","Padrão (\(globalSavePhotos ? "Ativado":"Desativado"))"),("Sempre","Sempre"),("Nunca","Nunca")]
    }
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Salvar no Fotos",left:nil,action:{}) {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,11)
            ScrollView{
                VStack(spacing:13){
                    Text("Preferência de salvamento das fotos e dos vídeos recebidos no Fotos. Nesta versão, a escolha é local.")
                        .font(.system(size:13.5))
                        .foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                        .padding(.horizontal,16).padding(.vertical,12)
                        .frame(maxWidth:.infinity,minHeight:64)
                        .background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
                    AccountCard(sheet:true){
                        ForEach(options,id:\.value){option in
                            Button{
                                if model.setSavePhotosPreference(id,option.value){dismiss()}
                            }label:{
                                HStack(spacing:14){
                                    Image(systemName:"checkmark")
                                        .font(.system(size:20,weight:.semibold))
                                        .foregroundStyle(accent).opacity(option.value==current ? 1:0)
                                        .frame(width:25).accessibilityHidden(true)
                                    Text(option.label).font(.body).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:0)
                                }.padding(.horizontal,20).padding(.vertical,9).frame(minHeight:50).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                             .accessibilityAddTraits(current==option.value ? .isSelected:[])
                            if option.value != "Nunca"{AccountDivider(leading:16)}
                        }
                    }
                }.padding(.horizontal,16).padding(.top,11).padding(.bottom,12)
            }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
        .background(accountSheetBackground)
        .presentationDetents([.height(319)]).pixelBottomSheetLayout([.height(319)], grabber: false)
        .presentationContentInteraction(.scrolls)
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
    }
}
