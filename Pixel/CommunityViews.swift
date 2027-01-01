import SwiftUI
import UIKit
import PhotosUI

private let communityGreen=Color(red:0.80,green:0.98,blue:0.79)
private let communityDefaultDescription="Olá! Esta comunidade foi criada para que os membros possam conversar em grupos de assuntos específicos e receber avisos importantes."
private struct CommunityGroup:Identifiable,Codable,Hashable{
    var id=UUID();var title:String;var preview:String;var date:String;var members:Int;var joined:Bool;var archived=false;var announcement=false;var chatID:UUID?=nil;var icon:Int=0;var memberCountKnown:Bool?=nil;var photoJPEG:Data?=nil
}
private struct PixelCommunityDemo:Identifiable,Codable,Hashable{
    var id=UUID();var title:String;var description:String;var icon:Int=0;var admin=false;var groups:[CommunityGroup];var photoJPEG:Data?=nil
    var announcements:CommunityGroup?{groups.first{$0.announcement}}
    var memberCount:Int{groups.filter{$0.joined && !$0.announcement}.map(\.members).max() ?? 1}
}
private let communityExamples:[PixelCommunityDemo] = [
    .init(title:"Clube criativo",description:"Um espaço para quem gosta de trocar ideias.",icon:1,groups:[
        .init(title:"Avisos",preview:"Bem-vindo(a) à comunidade!",date:"25/11/2026",members:45,joined:true,archived:true,announcement:true),
        .init(title:"Bate-papo criativo",preview:"Uma pessoa entrou usando o link.",date:"Ontem",members:24,joined:true,archived:true,icon:2),
        .init(title:"Geral",preview:"Converse com a comunidade.",date:"",members:59,joined:false,icon:3),
        .init(title:"Projetos",preview:"Compartilhe suas ideias.",date:"",members:13,joined:false,icon:2)
    ]),
    .init(title:"🎨 Ideias e projetos ✨",description:"Reúna pessoas interessadas em novos projetos.",icon:4,groups:[
        .init(title:"Avisos",preview:"Equipe Pixel: novidades desta semana…",date:"terça-feira",members:28,joined:true,announcement:true),
        .init(title:"Inspirações",preview:"Compartilhe inspirações.",date:"",members:18,joined:false,icon:1)
    ])
]
private struct CommunityPeopleGlyph:View{
    var color:Color;var triple=true;var size:CGFloat=28
    var body:some View{Canvas{g,b in
        let u=b.width/48
        func head(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){g.fill(Path(ellipseIn:CGRect(x:(x-r)*u,y:(y-r)*u,width:r*2*u,height:r*2*u)),with:.color(color))}
        func body(_ x:CGFloat,_ width:CGFloat,_ top:CGFloat,_ bottom:CGFloat){var p=Path();p.move(to:CGPoint(x:(x-width/2)*u,y:bottom*u));p.addQuadCurve(to:CGPoint(x:(x+width/2)*u,y:bottom*u),control:CGPoint(x:x*u,y:(top-width*0.53)*u));p.closeSubpath();g.fill(p,with:.color(color))}
        if triple{head(10,16,5);head(38,16,5);body(9,17,25,34);body(39,17,25,34);head(24,12,7);body(24,28,24,37)}
        else{head(15,15,6);head(34,17,5);body(34,21,27,36);body(15,26,25,36)}
    }.frame(width:size,height:size)}
}
private struct CommunityMegaphone:View{
    var color:Color=communityGreen
    var body:some View{Canvas{g,b in let x=b.width/32;func point(_ a:CGFloat,_ b:CGFloat)->CGPoint{CGPoint(x:a*x,y:b*x)}
        var p=Path();p.move(to:point(11,10));p.addQuadCurve(to:point(21,4),control:point(16,9));p.addQuadCurve(to:point(24,6),control:point(24,3));p.addLine(to:point(24,25));p.addQuadCurve(to:point(21,26),control:point(24,28));p.addQuadCurve(to:point(11,20),control:point(16,22));p.closeSubpath();g.fill(p,with:.color(color))
        g.fill(Path(roundedRect:CGRect(x:2*x,y:10*x,width:7*x,height:10*x),cornerRadius:3*x),with:.color(color))
        var grip=Path();grip.move(to:point(7,22));grip.addLine(to:point(11,22));grip.addLine(to:point(14,28));grip.addQuadCurve(to:point(10,30),control:point(15,31));grip.closeSubpath();g.fill(grip,with:.color(color))
        for k in 0..<2{var arc=Path();let v=CGFloat(k)*3;arc.move(to:point(26+v,9-v));arc.addQuadCurve(to:point(26+v,21+v),control:point(32+v,15));g.stroke(arc,with:.color(color),style:StrokeStyle(lineWidth:1.7*x,lineCap:.round))}
    }}
}
private struct CommunityAvatar:View{
    var icon:Int;var announcement=false;var square=false;var size:CGFloat=40;var photoJPEG:Data?=nil
    private let backgrounds:[Color]=[Color(white:0.25),Color(red:0.18,green:0.29,blue:0.44),Color(red:0.20,green:0.12,blue:0.09),Color(white:0.80),Color(red:0.30,green:0.20,blue:0.36),Color(red:0.13,green:0.32,blue:0.28)]
    private var background:Color{announcement ? Color(red:0.035,green:0.20,blue:0.15):backgrounds[max(0,icon)%backgrounds.count]}
    var body:some View{ZStack{
        if square{RoundedRectangle(cornerRadius:size*0.23).fill(background)}else{Circle().fill(background)}
        if let photoJPEG,let image=UIImage(data:photoJPEG){
            Image(uiImage:image).resizable().scaledToFill().frame(width:size,height:size)
                .clipShape(RoundedRectangle(cornerRadius:square ? size*0.23:size/2))
        }else if announcement{CommunityMegaphone().frame(width:size*0.57,height:size*0.57)}
        else if icon==3{Image(systemName:"bubble.left.fill").font(.system(size:size*0.49)).foregroundStyle(.white).overlay{Image(systemName:"ellipsis").font(.system(size:size*0.18,weight:.bold)).foregroundStyle(.gray).offset(y:-size*0.02)}}
        else if icon>5{Image(systemName:["star.fill","leaf.fill","sparkles","heart.fill","paintpalette.fill","sun.max.fill"][icon%6]).font(.system(size:size*0.48)).foregroundStyle(.white)}
        else{CommunityPeopleGlyph(color:icon==2 ? Color(red:0.99,green:0.62,blue:0.48):Color(white:0.76),triple:square,size:size*0.58)}
    }.frame(width:size,height:size).accessibilityHidden(true)}
}
private struct CommunityLinkedGroupAvatar:View{
    @EnvironmentObject private var model:PixelStore
    let group:CommunityGroup
    var size:CGFloat
    var body:some View{
        if !group.announcement,let id=group.chatID,let chat=model.chat(id){
            Avatar(initials:chat.initials,color:chat.color,size:size,photoJPEG:chat.groupPreferences?.photoJPEG)
        }else{
            CommunityAvatar(icon:group.icon,announcement:group.announcement,size:size,photoJPEG:group.photoJPEG)
        }
    }
}
@MainActor private func communityGroupNames(_ group:Conversation,model:PixelStore)->String{
    let ids=group.groupPreferences?.members ?? []
    let names=ids.compactMap{model.chat($0)?.title}
    if !names.isEmpty{return (["Você"]+names).joined(separator:", ")}
    if group.groupPreferences?.membersKnown == true{return "Você"}
    return "Participantes não detalhados"
}
private func communityGroupFromChat(_ chat:Conversation)->CommunityGroup{
    let p=chat.groupPreferences
    let known=p?.membersKnown == true || !(p?.members ?? []).isEmpty
    let count=known ? (p?.members.count ?? 0)+1:1
    let date=chat.messages.last?.date.formatted(.dateTime.day().month()) ?? "Hoje"
    let preview=chat.messages.last.map{chatMessageSnippet($0)} ?? "Grupo adicionado"
    return CommunityGroup(title:chat.title,preview:preview,date:date,members:count,joined:true,archived:chat.archived,chatID:chat.id,icon:2,memberCountKnown:known)
}
private struct CommunityIllustration:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    var body:some View{ZStack{
        RoundedRectangle(cornerRadius:17).fill(Color(red:0.87,green:1,blue:0.83)).overlay{RoundedRectangle(cornerRadius:17).stroke(Color(white:0.12),lineWidth:1.5)}.frame(width:204,height:143)
        CommunityPeopleGlyph(color:pixelGreen,size:43).offset(x:-65,y:-43)
        VStack(spacing:9){ForEach(0..<3){i in RoundedRectangle(cornerRadius:10).fill(i==0 ? .white:Color(red:0.03,green:0.78,blue:0.64)).overlay{RoundedRectangle(cornerRadius:10).stroke(Color(white:0.12),lineWidth:1.5);VStack(alignment:.leading,spacing:6){Rectangle().fill(Color.black.opacity(0.8)).frame(width:43,height:1.5);Rectangle().fill(Color.black.opacity(0.8)).frame(width:31,height:1.5)}.offset(x:13)}.frame(width:101,height:32)}}.offset(x:34)
        CommunityMegaphone(color:pixelGreen).frame(width:80,height:80).rotationEffect(.degrees(-19)).offset(x:-86,y:38)
        Image(systemName:"pencil.line").font(.system(size:37,weight:.bold)).foregroundStyle(Color(red:0.37,green:0.69,blue:0.15)).rotationEffect(.degrees(-14)).offset(x:10,y:-49)
        Image(systemName:"plus.forwardslash.minus").font(.system(size:26,weight:.medium)).foregroundStyle(.black).padding(7).background(.white,in:RoundedRectangle(cornerRadius:10)).rotationEffect(.degrees(-20)).offset(x:-15,y:6)
        Image(systemName:"leaf.fill").font(.system(size:39)).foregroundStyle(Color(red:0.61,green:0.83,blue:0.28)).rotationEffect(.degrees(-32)).offset(x:1,y:46)
    }.frame(width:250,height:170)}
}

private enum CommunityRoute:Hashable{case detail(UUID),chat(UUID)}
struct CommunitiesView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.communities.demo.v1") private var saved=Data()
    @State private var items=communityExamples
    @State private var intro=false
    @State private var create=false
    @State private var route:CommunityRoute?
    @State private var offset:CGFloat=0
    private var collapse:CGFloat{min(1,max(0,offset/60))}
    var body:some View{GeometryReader{geo in let top=geo.safeAreaInsets.top
        ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            ScrollView{VStack(alignment:.leading,spacing:28){
                Color.clear.frame(height:top+108).background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("community-tab")).minY)}}
                ForEach(items){c in VStack(alignment:.leading,spacing:12){
                    HStack(alignment:.center,spacing:12){Text(c.title).font(.system(size:22,weight:.semibold)).lineLimit(2).truncationMode(.tail).layoutPriority(1);Spacer(minLength:4);Button{route = .detail(c.id)}label:{Text("Mostrar todos").font(.system(size:15,weight:.semibold)).lineLimit(1).fixedSize(horizontal:true,vertical:false).padding(.horizontal,12).frame(minHeight:44).background(pixelSurface(0.13),in:Capsule())}.buttonStyle(.plain)}
                    let rows=c.groups.filter{$0.announcement || $0.joined}.prefix(2)
                    ForEach(rows){g in Button{openGroup(group:g,community:c.id)}label:{CommunityListRow(group:g)}.buttonStyle(.plain);if g.id != rows.last?.id{Rectangle().fill(pixelDivider).frame(height:0.5).padding(.leading,52)}}
                }}
                if items.isEmpty{ContentUnavailableView("Nenhuma comunidade",systemImage:"person.3",description:Text("Crie uma comunidade fictícia para começar."))}
                Rectangle().fill(pixelDivider).frame(height:0.5)
                Spacer(minLength:100)
            }.padding(.horizontal,16).frame(minHeight:geo.size.height+top,alignment:.top)}.coordinateSpace(name:"community-tab").scrollIndicators(.hidden).onPreferenceChange(PixelOffsetKey.self){offset=$0}
            VStack(spacing:0){HStack{Spacer();PixelRoundButton(icon:"plus",glyph:28,color:pixelAccentButtonInk,tint:pixelGreen,label:"Criar comunidade"){intro=true}}.overlay{Text("Comunidades").font(.headline).opacity(collapse).allowsHitTesting(false)}.padding(.horizontal,16).frame(height:44);Text("Comunidades").font(.system(size:34,weight:.bold)).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16).padding(.top,17).opacity(1-collapse).offset(y:-collapse*45)}.padding(.top,top+1).frame(height:top+106-collapse*54,alignment:.top).clipped().background{PixelHeaderBackdropSurface(progress:Double(collapse),base:pixelBackground)}
        }.ignoresSafeArea(edges:.top)
    }.toolbar(.hidden,for:.navigationBar).toolbar(route != nil || intro || create ? .hidden:.visible,for:.tabBar)
        .onAppear{
            if let d=try? JSONDecoder().decode([PixelCommunityDemo].self,from:saved){items=d}
            // Recover links created with older builds without a community ID.
            for community in items {
                for group in community.groups {
                    guard let id=group.chatID,let chat=model.chat(id) else{continue}
                    if chat.communityID != community.id {model.setCommunity(id,communityID:community.id)}
                    var p=chat.groupPreferences ?? DemoGroupPreferences()
                    p.communityName=community.title;p.communityMemberCount=group.memberCountKnown == false ? nil:group.members;p.announcement=group.announcement;if let photo=group.photoJPEG{p.photoJPEG=photo}
                    if Optional(p) != chat.groupPreferences {model.setGroupPreferences(id,p)}
                }
            }
        }
        .onChange(of:saved){_,value in
            if let decoded=try? JSONDecoder().decode([PixelCommunityDemo].self,from:value),decoded != items{items=decoded}
        }
        .onChange(of:items){_,v in
            if let data=try? JSONEncoder().encode(v),data != saved{saved=data}
        }
        .sheet(isPresented:$intro){CommunityIntroDemo{intro=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.35){create=true}}}
        .sheet(isPresented:$create){CommunityCreateDemo{item in items.insert(item,at:0);create=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.35){route = .detail(item.id)}}}
        .navigationDestination(item:$route){r in switch r{
            case .detail(let id):if let current=items.first(where:{$0.id==id}){CommunityDetailDemo(community:Binding(get:{items.first(where:{$0.id==id}) ?? current},set:{v in if let i=items.firstIndex(where:{$0.id==id}){items[i]=v}}),onLeave:{
                for linkedGroup in (items.first(where:{$0.id==id}) ?? current).groups {
                    guard let chatID=linkedGroup.chatID,let chat=model.chat(chatID) else{continue}
                    model.setCommunity(chatID,communityID:nil)
                    if var p=chat.groupPreferences {
                        p.communityName=nil;p.communityMemberCount=nil;p.announcement=nil
                        model.setGroupPreferences(chatID,p)
                    }
                }
                items.removeAll{$0.id==id};route=nil
            },onChat:{g in resolveGroup(group:g,community:id)})}
            case .chat(let id):ChatView(id:id)
        }}
    }
    private func openGroup(group:CommunityGroup,community:UUID){if let id=resolveGroup(group:group,community:community){route = .chat(id)}}
    private func resolveGroup(group:CommunityGroup,community:UUID)->UUID?{
        guard let ci=items.firstIndex(where:{$0.id==community}),let gi=items[ci].groups.firstIndex(where:{$0.id==group.id})else{return nil}
        let id:UUID
        if let existing=group.chatID,model.chat(existing) != nil { id=existing }
        else if let created=model.createConversation(group.announcement ? "Avisos · "+items[ci].title:group.title,isGroup:true) {
            id=created;items[ci].groups[gi].chatID=created
            if group.archived {model.toggleArchive(created)}
        } else {return nil}
        model.setCommunity(id,communityID:community)
        var preferences=model.chat(id)?.groupPreferences ?? DemoGroupPreferences()
        preferences.communityName=items[ci].title
        preferences.communityMemberCount=group.memberCountKnown == false ? nil:group.members
        preferences.announcement=group.announcement
        if let photo=group.photoJPEG{preferences.photoJPEG=photo}
        model.setGroupPreferences(id,preferences)
        return id
    }
}
private struct CommunityListRow:View{
    let group:CommunityGroup
    var body:some View{HStack(alignment:.center,spacing:12){CommunityLinkedGroupAvatar(group:group,size:40);VStack(alignment:.leading,spacing:4){HStack{Text(group.title).font(.system(size:17)).lineLimit(1).truncationMode(.tail).layoutPriority(1);Spacer(minLength:6);Text(group.date).font(.system(size:14)).foregroundStyle(pixelMuted).lineLimit(1).fixedSize(horizontal:true,vertical:false)};HStack{Text(group.preview).font(.system(size:15)).foregroundStyle(pixelMuted).lineLimit(1);Spacer(minLength:4);if group.announcement{Image(systemName:"pin.fill").foregroundStyle(pixelMuted).rotationEffect(.degrees(45))}}}}.frame(minHeight:56).contentShape(Rectangle())}
}
private struct CommunityIntroDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var onStart:()->Void
    @State private var examples=false
    var body:some View{VStack(spacing:18){
        ZStack(alignment:.topTrailing){CommunityIllustration().frame(maxWidth:.infinity);PixelRoundButton(icon:"xmark",glyph:26,label:"Fechar"){dismiss()}}
        Text("Criar comunidade").font(.system(size:34,weight:.bold)).multilineTextAlignment(.center).padding(.top,4)
        Text("Reúna pessoas do seu bairro, da sua escola e muito mais em um só lugar. Crie grupos para assuntos específicos e envie avisos a todos com facilidade.").font(.system(size:17)).multilineTextAlignment(.center)
        Button("Exemplos de comunidades"){examples=true}.font(.system(size:16,weight:.semibold)).foregroundStyle(pixelGreen).padding(.vertical,3)
        AccountPrimaryButton(title:"Começar",action:onStart)
        Spacer(minLength:0)
    }.padding(16).padding(.top,14).background(accountSheetCard).presentationDetents([.height(535),.large]).presentationCornerRadius(36).presentationDragIndicator(.hidden).sheet(isPresented:$examples){CommunityExamplesDemo()}}
}
private struct CommunityExamplesDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var body:some View{VStack(spacing:0){AccountHeader(title:"Exemplos de comunidades",left:.close,action:{dismiss()}){EmptyView()}.padding(.top,12);ScrollView{VStack(alignment:.leading,spacing:20){ForEach([("Escola","Avisos, turmas e atividades","graduationcap.fill"),("Bairro","Segurança, eventos e vizinhança","house.fill"),("Clube","Projetos, encontros e interesses em comum","person.3.fill")],id:\.0){title,detail,icon in AccountCard(sheet:true){HStack(spacing:14){Image(systemName:icon).font(.system(size:28)).foregroundStyle(pixelGreen).frame(width:60,height:60).background(Color.green.opacity(0.12),in:RoundedRectangle(cornerRadius:16));VStack(alignment:.leading,spacing:5){Text(title).font(.title3.bold());Text(detail).foregroundStyle(pixelMuted)};Spacer(minLength:0)}.padding(16)}}}.padding(16)}.scrollIndicators(.hidden)}.background(accountSheetBackground).presentationCornerRadius(38)}
}
private struct CommunityCreateDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.communities.demo.v1") private var savedCommunities=Data()
    var sourceGroupID:UUID?=nil
    
    @Environment(\.dismiss) private var dismiss
    var onCreate:(PixelCommunityDemo)->Void
    @State private var name=""
    @State private var description=communityDefaultDescription
    @State private var picture=0
    @State private var pictureJPEG:Data?
    @State private var examples=false
    @State private var pictures=false
    @State private var createScrollOffset:CGFloat=0
    @State private var createHeaderHeight:CGFloat=66
    @FocusState private var focus:Bool
    @State private var groupSelection=Set<UUID>()
    @State private var groupSelectionLoaded=false
    @State private var editingGroups=false
    @State private var selectionChanged=false
    private var alreadyLinked:Set<UUID>{
        let communities=(try? JSONDecoder().decode([PixelCommunityDemo].self,from:savedCommunities)) ?? communityExamples
        return Set(communities.flatMap{$0.groups.compactMap(\.chatID)})
    }
    private var eligibleGroups:[Conversation]{
        let linked=alreadyLinked
        return model.conversations.filter{
            $0.group && $0.communityID == nil && !linked.contains($0.id) && ($0.locked != true || $0.id==sourceGroupID)
        }
    }
    private var selectedGroups:[Conversation]{
        let groups=eligibleGroups.filter{groupSelection.contains($0.id)}
        // Keep the originating group first, independently of chat recency.
        return groups.filter{$0.id==sourceGroupID}+groups.filter{$0.id != sourceGroupID}
    }
    private var valid:Bool{!name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    var body:some View{ZStack(alignment:.top){accountSheetBackground.ignoresSafeArea()
        ScrollView{VStack(spacing:28){
            Color.clear.frame(height:max(0,createHeaderHeight-8))
                .background{GeometryReader{g in
                    Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("new-community-scroll")).minY)
                }}
            Button{examples=true}label:{HStack{Image(systemName:"lightbulb.fill").font(.system(size:24));Spacer();Text("Exemplos de comunidades").font(.system(size:17,weight:.semibold));Spacer()}.foregroundStyle(pixelGreen).padding(.horizontal,18).frame(height:56).background(accountSheetCard,in:Capsule())}.buttonStyle(.plain)
            Button{pictures=true;focus=false}label:{VStack(spacing:14){CommunityAvatar(icon:picture,square:true,size:104,photoJPEG:pictureJPEG).overlay(alignment:.bottomTrailing){Image(systemName:"arrow.clockwise").font(.system(size:20)).foregroundStyle(.black).frame(width:32,height:32).background(pixelGreen,in:Circle()).offset(x:7,y:7)};Text("Adicionar foto").font(.system(size:17)).foregroundStyle(pixelGreen)}}.buttonStyle(.plain).padding(.top,-10)
            TextField("Nome da comunidade",text:$name).font(.system(size:17)).padding(.horizontal,20).frame(height:53).background(accountSheetCard,in:Capsule()).focused($focus)
            TextField("Descrição da comunidade",text:$description,axis:.vertical).lineLimit(5...8).font(.system(size:17)).padding(16).frame(minHeight:150,alignment:.topLeading).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
            if sourceGroupID != nil{groupSelectionSection}
            Spacer(minLength:95)
        }.padding(.horizontal,16).padding(.bottom,25)}
        .coordinateSpace(name:"new-community-scroll")
        .modifier(PixelAccountScrollTracking(offset:$createScrollOffset))
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        AccountHeader(title:"Nova comunidade",left:.close,action:{dismiss()}){EmptyView()}.padding(.top,12)
            .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
            .background{PixelScrollHeaderBackdrop(offset:createScrollOffset,base:accountSheetBackground)}
        VStack{Spacer();Button(action:createCommunity){Text("Criar comunidade").font(.system(size:17,weight:.semibold)).foregroundStyle(valid ? .black:pixelMuted).frame(maxWidth:.infinity).frame(height:45).background(valid ? pixelGreen:pixelSurface(0.27),in:Capsule()).overlay{Capsule().strokeBorder(.white.opacity(0.12))}}.buttonStyle(.plain).disabled(!valid).padding(.horizontal,24).padding(.bottom,focus ? 6:25)}
    }.onPreferenceChange(AccountHeaderHeightKey.self){createHeaderHeight=$0}
    .presentationCornerRadius(38).presentationDragIndicator(.hidden).presentationDetents([.large])
    .sheet(isPresented:$examples){CommunityExamplesDemo()}.sheet(isPresented:$pictures){CommunityPicturePicker{icon,data in picture=icon;pictureJPEG=data;pictures=false}}
    .sheet(isPresented:$editingGroups){CommunityGroupSelectionSheet(groups:eligibleGroups,selected:groupSelection){groupSelection=$0}}
    .onAppear{
        if !groupSelectionLoaded{
            groupSelectionLoaded=true
            if let id=sourceGroupID,eligibleGroups.contains(where:{$0.id==id}){groupSelection=[id]}
        }
    }
    .alert("Grupos indisponíveis",isPresented:$selectionChanged){Button("OK",role:.cancel){}}message:{Text("Os grupos já associados a outra comunidade foram removidos da seleção. Revise os grupos e tente novamente.")}
    }
    private var groupSelectionSection:some View{
        VStack(alignment:.leading,spacing:10){
            HStack{
                Text("GRUPOS DESTA COMUNIDADE").font(.caption.weight(.semibold)).foregroundStyle(pixelMuted)
                Spacer(minLength:6)
                Button("Editar"){focus=false;editingGroups=true}
                    .font(.body.weight(.semibold)).foregroundStyle(pixelGreen)
                    .frame(minHeight:44).buttonStyle(.plain)
            }.padding(.horizontal,16)
            AccountCard(sheet:true){
                if selectedGroups.isEmpty{
                    Text("Nenhum grupo selecionado").font(.subheadline).foregroundStyle(pixelMuted)
                        .padding(16).frame(maxWidth:.infinity,alignment:.leading)
                }else{
                    ForEach(selectedGroups){chat in
                        CommunityGroupChoiceRow(chat:chat)
                        if chat.id != selectedGroups.last?.id{AccountDivider(leading:74)}
                    }
                }
            }
            AccountNote(text:"Os grupos selecionados serão associados sem criar novas conversas.")
        }
    }
    private func createCommunity(){
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else{return}
        let eligibleIDs=Set(eligibleGroups.map(\.id))
        if !groupSelection.isSubset(of:eligibleIDs){
            groupSelection=groupSelection.intersection(eligibleIDs)
            selectionChanged=true
            return
        }
        let notices=CommunityGroup(title:"Avisos",preview:"Bem-vindo(a) à comunidade!",date:"Hoje",members:1,joined:true,announcement:true)
        let groups=sourceGroupID == nil ? []:selectedGroups.map(communityGroupFromChat)
        let new=PixelCommunityDemo(title:clean,description:description,icon:picture,admin:true,groups:[notices]+groups,photoJPEG:pictureJPEG)
        onCreate(new);dismiss()
    }
}
private struct CommunityGroupChoiceRow:View{
    @EnvironmentObject private var model:PixelStore
    let chat:Conversation
    var selected:Bool?=nil
    @Environment(\.pixelAccent) private var accent
    var body:some View{
        HStack(spacing:13){
            Avatar(initials:chat.initials,color:chat.color,size:45,photoJPEG:chat.groupPreferences?.photoJPEG)
            VStack(alignment:.leading,spacing:4){
                Text(chat.title).font(.body.weight(.semibold)).lineLimit(1).truncationMode(.tail)
                Text(communityGroupNames(chat,model:model)).font(.footnote).foregroundStyle(pixelMuted)
                    .lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength:5)
            if let selected{
                Image(systemName:selected ? "checkmark.circle.fill":"circle").font(.system(size:23)).foregroundStyle(selected ? accent:pixelMuted).accessibilityHidden(true)
            }
        }.padding(.horizontal,16).padding(.vertical,10).frame(minHeight:65).contentShape(Rectangle())
    }
}
private struct CommunityGroupSelectionSheet:View{
    @Environment(\.dismiss) private var dismiss
    let groups:[Conversation]
    @State var selected:Set<UUID>
    var onSave:(Set<UUID>)->Void
    @State private var search=""
    private var filtered:[Conversation]{groups.filter{search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)}}
    var body:some View{
        VStack(spacing:10){
            AccountHeader(title:"Editar grupos",left:.close,action:{dismiss()}){
                AccountPill(text:"Concluir"){onSave(selected);dismiss()}
            }.padding(.top,16)
            PixelSearchField(text:$search,placeholder:"Pesquisar grupos",glass:true).padding(.horizontal,16)
            ScrollView{
                AccountCard(sheet:true){
                    ForEach(filtered){chat in
                        Button{if selected.contains(chat.id){selected.remove(chat.id)}else{selected.insert(chat.id)}}label:{
                            CommunityGroupChoiceRow(chat:chat,selected:selected.contains(chat.id))
                        }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(chat.id) ? .isSelected:[])
                        if chat.id != filtered.last?.id{AccountDivider(leading:74)}
                    }
                }.padding(16)
                if filtered.isEmpty{ContentUnavailableView("Nenhum grupo disponível",systemImage:"person.2")}
                AccountNote(text:"Só são exibidos os grupos locais que ainda não pertencem a nenhuma comunidade.")
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38)
    }
}
private struct CommunityPicturePicker:View{
    @Environment(\.dismiss) private var dismiss
    var onChoose:(Int,Data?)->Void
    @State private var selection:String?
    @State private var search=""
    @State private var camera=false
    @State private var pendingPhoto:Data?
    @State private var loading=false
    @State private var failed=false
    @State private var picker:PhotosPickerItem?
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:selection ?? "Adicionar foto do perfil",left:selection == nil ? nil:.back,action:{selection=nil}){
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }
            ScrollView{
                VStack(spacing:12){
                    if selection==nil{
                        AccountCard(sheet:true){
                    Button{camera=true}label:{actionRow("Tirar foto","camera")}.buttonStyle(.plain)
                    AccountDivider()
                    PhotosPicker(selection:$picker,matching:.images){actionRow("Escolher foto","photo")}.buttonStyle(.plain)
                    AccountDivider()
                    Button{selection="Emoji e figurinha"}label:{actionRow("Emoji e figurinha","face.smiling")}.buttonStyle(.plain)
                }
            }else{
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:10){
                    ForEach(1..<13){i in Button{onChoose(i,nil);dismiss()}label:{CommunityAvatar(icon:i,square:true,size:65)}.buttonStyle(.plain)}
                }
            }
                    if loading{ProgressView("Carregando foto…")}
                }
            }.scrollIndicators(.hidden)
        }
        .padding(16).background(accountSheetBackground)
        // Three source rows use a fixed, compact sheet. The separate emoji
        // catalog may open larger so every choice remains accessible.
        .presentationDetents(selection==nil ? [.height(254)]:[.large])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(38)
        .fullScreenCover(isPresented:$camera,onDismiss:{if let data=pendingPhoto{pendingPhoto=nil;onChoose(0,data);dismiss()}}){
            PixelCameraCapture(onPhoto:{pendingPhoto=$0})
        }
        .onChange(of:picker){_,item in
            guard let item else{return}
            loading=true
            Task{@MainActor in
                defer{picker=nil;loading=false}
                guard let bytes=try? await item.loadTransferable(type:Data.self),
                      let jpeg=PixelPhotoJPEG.decode(bytes,maxDimension:800) else{failed=true;return}
                onChoose(0,jpeg);dismiss()
            }
        }.alert("Não foi possível abrir a foto",isPresented:$failed){Button("OK",role:.cancel){}}
    }
    private func actionRow(_ title:String,_ icon:String)->some View{
        HStack(spacing:18){Image(systemName:icon).font(.system(size:22)).frame(width:28);Text(title).font(.system(size:17));Spacer()}
            .padding(.horizontal,18).frame(minHeight:51).contentShape(Rectangle())
    }
}

private struct CommunityDetailDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Binding var community:PixelCommunityDemo
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var onLeave:()->Void
    var onChat:(CommunityGroup)->UUID?
    @State private var chatID:UUID?
    @State private var menu=false
    @State private var showArchived=false
    @State private var details=false
    @State private var add=false
    @State private var leaveConfirm=false
    @State private var join:CommunityGroup?
    @State private var offset:CGFloat=0
    private var archived:[CommunityGroup]{community.groups.filter{$0.joined && $0.archived && !$0.announcement}}
    private var participating:[CommunityGroup]{community.groups.filter{$0.joined && !$0.archived && !$0.announcement}}
    private var available:[CommunityGroup]{community.groups.filter{!$0.joined && !$0.announcement}}
    var body:some View{GeometryReader{geo in let top=geo.safeAreaInsets.top
        ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            ScrollView{VStack(alignment:.leading,spacing:0){
                // Only reserve the unified header's expanded height in the scroll
                // content. Its identity row and navigation controls live together
                // on the one material surface above.
                Color.clear.frame(height:top+144).background {
                    GeometryReader { g in
                        Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("community-detail")).minY)
                    }
                }
                if let notice=community.announcements{Button{chatID=onChat(notice)}label:{detailRow(notice,available:false)}.buttonStyle(.plain)}
                Text("Grupos de que você participa").font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted).padding(.horizontal,16).padding(.top,20).padding(.bottom,12)
                ForEach(participating){g in Button{chatID=onChat(g)}label:{detailRow(g,available:false)}.buttonStyle(.plain);divider}
                if !archived.isEmpty{Button{withAnimation(.snappy){showArchived.toggle()}}label:{HStack(spacing:20){Image(systemName:"archivebox").font(.system(size:22)).frame(width:48);Text(showArchived ? "Ocultar grupos arquivados":"Mostrar grupos arquivados").font(.system(size:17,weight:.semibold)).lineLimit(2).truncationMode(.tail);Spacer(minLength:4);Image(systemName:showArchived ? "chevron.up":"chevron.down")}.foregroundStyle(pixelMuted).padding(.horizontal,20).frame(height:58)}.buttonStyle(.plain)}
                if showArchived{ForEach(archived){g in Button{chatID=onChat(g)}label:{detailRow(g,available:false)}.buttonStyle(.plain);divider}}
                if participating.isEmpty && archived.isEmpty{Text("Nenhum grupo adicional").foregroundStyle(pixelMuted).font(.system(size:15)).padding(.horizontal,16).padding(.vertical,12)}
                if !available.isEmpty{Text("Grupos em que você pode entrar").font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted).padding(.horizontal,16).padding(.top,20).padding(.bottom,12);ForEach(available){g in Button{join=g}label:{detailRow(g,available:true)}.buttonStyle(.plain);if g.id != available.last?.id{divider}}}
                Color.clear.frame(height:16)
            }}
            .coordinateSpace(name:"community-detail")
            .scrollIndicators(.hidden)
            .onPreferenceChange(PixelOffsetKey.self){offset=$0}
            .safeAreaInset(edge:.bottom,spacing:0){
                // The action reserves real space in the scroll viewport, so
                // every group can be brought completely above it.
                Button{add=true}label:{
                    HStack(spacing:10){Image(systemName:"plus").font(.system(size:22,weight:.semibold));Text("Adicionar grupo").font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)}
                        .foregroundStyle(.black).frame(maxWidth:.infinity).frame(height:45).background(pixelGreen,in:Capsule())
                }.buttonStyle(.plain)
                    .padding(.horizontal,24).padding(.top,12).padding(.bottom,44)
                    .background { Rectangle().fill(pixelBackground).ignoresSafeArea(edges:.bottom) }
            }
            unifiedCommunityHeader(top:top)
            if menu { Color.black.opacity(0.002).ignoresSafeArea().onTapGesture{menu=false} }
            PixelGlassMorphMenu(expanded:$menu,menuWidth:252,menuHeight:122,anchor:.topTrailing) {
                VStack(spacing:0){menuRow("Dados da comunidade","info.circle"){details=true;menu=false};menuRow("Sair da comunidade","rectangle.portrait.and.arrow.right",destructive:true){menu=false;leaveConfirm=true}}.padding(.vertical,7)
            }.padding(.top,top).padding(.trailing,16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
        }.ignoresSafeArea(edges:.top)
    }.toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    .navigationDestination(item:$chatID){id in ChatView(id:id)}
    .sheet(isPresented:$details){CommunityInfoDemo(community:$community,onLeave:{details=false;leaveConfirm=true})}
    .sheet(isPresented:$add){CommunityAddGroupDemo(existing:Set(community.groups.map(\.title))){new in
        community.groups.append(new)
        if let id=new.chatID {
            model.setCommunity(id,communityID:community.id)
            var prefs=model.chat(id)?.groupPreferences ?? DemoGroupPreferences()
            prefs.communityName=community.title
            prefs.communityMemberCount=new.memberCountKnown == false ? nil:new.members
            model.setGroupPreferences(id,prefs)
        }
        add=false
    }}
    .sheet(item:$join){g in CommunityJoinDemo(group:g,community:community.title){if let ix=community.groups.firstIndex(where:{$0.id==g.id}){community.groups[ix].joined=true;community.groups[ix].members+=1};join=nil}}
    .confirmationDialog("Sair da comunidade?",isPresented:$leaveConfirm,titleVisibility:.visible){Button("Sair da comunidade",role:.destructive){onLeave();dismiss()};Button("Cancelar",role:.cancel){}}message:{Text("Remove apenas a comunidade fictícia desta prévia.")}
    }
    private func unifiedCommunityHeader(top: CGFloat) -> some View {
        let collapsed = max(0, offset)
        let stretch = max(0, -offset)
        let remaining = max(0, 100-collapsed) + stretch
        let headerHeight = top+44+remaining
        return ZStack(alignment:.top) {
            // A single full-width material from the status area through the
            // identity panel. Its lower edge travels with the scrolling list.
            PixelHeaderBackdropSurface()
                .allowsHitTesting(false)
            VStack(spacing:0) {
                Color.clear.frame(height:top+44)
                VStack(spacing:0) {
                    Color.clear.frame(height:12)
                    Button { details=true } label: {
                        HStack(spacing:14) {
                            CommunityAvatar(icon:community.icon,square:true,size:56,photoJPEG:community.photoJPEG)
                            VStack(alignment:.leading,spacing:3) {
                                Text(community.title).font(.system(size:22,weight:.bold)).lineLimit(2)
                                Text("Comunidade").font(.system(size:15)).foregroundStyle(pixelMuted)
                            }
                            Spacer(minLength:0)
                        }
                        .padding(.horizontal,16).frame(height:88)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                .offset(y:stretch-collapsed)
                .frame(height:remaining,alignment:.top)
                .clipped()
                .opacity(min(1,max(0,(100-collapsed)/45)))
                .allowsHitTesting(remaining>44)
            }
            VStack(spacing:0) {
                Color.clear.frame(height:top)
                HStack {
                    PixelRoundButton(icon:"chevron.left",glyph:24,label:"Voltar"){dismiss()}
                    Spacer()
                    Text(community.title).font(.headline).lineLimit(1)
                        .opacity(min(1,max(0,(collapsed-42)/35)))
                        .allowsHitTesting(false)
                    Spacer()
                    Color.clear.frame(width:44,height:44).accessibilityHidden(true)
                }.padding(.horizontal,16).frame(height:44)
            }
        }
        .frame(maxWidth:.infinity).frame(height:headerHeight,alignment:.top)
        .clipped()
    }
    private var divider:some View{Rectangle().fill(pixelDivider).frame(height:0.5).padding(.leading,84).padding(.trailing,16)}
    private func detailRow(_ g:CommunityGroup,available:Bool)->some View{
        HStack(spacing:13){CommunityLinkedGroupAvatar(group:g,size:56)
            VStack(alignment:.leading,spacing:4){HStack{Text(g.title).font(.system(size:17,weight:.semibold)).lineLimit(1).truncationMode(.tail).layoutPriority(1);Spacer(minLength:6);if !available{Text(g.date).font(.system(size:14)).foregroundStyle(pixelMuted).lineLimit(1).fixedSize(horizontal:true,vertical:false)}};Text(available ? "\(g.members) membros":g.preview).font(.system(size:15)).foregroundStyle(pixelMuted).lineLimit(1);if g.archived{Text("ARQUIVADA").font(.system(size:10,weight:.semibold)).foregroundStyle(.black).padding(.horizontal,4).padding(.vertical,2).background(Color(white:0.72),in:RoundedRectangle(cornerRadius:3))}}
            if available{Image(systemName:"chevron.right").foregroundStyle(Color(white:0.36)).font(.system(size:15,weight:.semibold))}
        }.padding(.horizontal,16).padding(.vertical,10).frame(minHeight:78).contentShape(Rectangle())
    }
    private func menuRow(_ title:String,_ icon:String,destructive:Bool=false,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:14){Image(systemName:icon).font(.system(size:21)).frame(width:30);Text(title).font(.system(size:17));Spacer(minLength:0)}.foregroundStyle(destructive ? Color(red:1,green:0.46,blue:0.48):.white).padding(.horizontal,20).frame(minHeight:53)}.buttonStyle(.plain)}
}
private struct CommunityJoinDemo: View {
    @Environment(\.dismiss) private var dismiss
    var group: CommunityGroup
    var community: String
    var onJoin: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // The header is fixed above the scrollable body. A short detent or
            // multiline group name can no longer push it into the rounded edge.
            AccountHeader(title:"Entrar no grupo",left:.close,action:{dismiss()}) { EmptyView() }
                .padding(.top,16)
                .fixedSize(horizontal:false,vertical:true)

            ScrollView {
                VStack(spacing:12) {
                    CommunityAvatar(icon:group.icon,size:84,photoJPEG:group.photoJPEG)
                        .padding(.top,8)
                    Text(group.title)
                        .font(.system(size:22,weight:.bold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                    Text("\(group.members) membros · "+community)
                        .font(.system(size:15))
                        .foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                    Text(group.preview)
                        .font(.system(size:17))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal:false,vertical:true)
                        .padding(.vertical,3)
                    AccountPrimaryButton(title:"Entrar no grupo"){onJoin();dismiss()}
                        .padding(.top,2)
                    AccountNote(text:"Participação fictícia, sem convite ou conexão a um servidor.",centered:true)
                }
                .frame(maxWidth:.infinity)
                .padding(.horizontal,18)
                .padding(.bottom,20)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background(accountSheetBackground)
        .presentationDetents([.height(450),.large])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
    }
}
private struct CommunityAddGroupDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var existing:Set<String>
    var onAdd:(CommunityGroup)->Void
    @State private var step=0
    @State private var title=""
    @State private var picture=2
    @State private var pictureJPEG:Data?
    @State private var choosePicture=false
    @State private var search=""
    private var groups:[Conversation]{model.conversations.filter{$0.group && $0.communityID == nil && !existing.contains($0.title) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}}
    var body:some View{VStack(spacing:16){
        AccountHeader(title:step==0 ? "Adicionar grupo":step==1 ? "Novo grupo":"Adicionar grupo existente",left:step==0 ? .close:.back,action:{if step>0{step=0}else{dismiss()}}){EmptyView()}
        if step==0{AccountCard(sheet:true){Button{step=1}label:{AccountRow(title:"Criar novo grupo",icon:.plus,color:pixelGreen)}.buttonStyle(.plain);AccountDivider();Button{step=2}label:{AccountRow(title:"Adicionar grupo existente",icon:.people,color:pixelGreen)}.buttonStyle(.plain)}}
        else if step==1{Button{choosePicture=true}label:{CommunityAvatar(icon:picture,size:90,photoJPEG:pictureJPEG).overlay(alignment:.bottomTrailing){Image(systemName:"camera.fill").font(.system(size:15)).frame(width:30,height:30).background(pixelGreen,in:Circle())}}.buttonStyle(.plain);TextField("Nome do grupo",text:$title).padding(18).background(accountSheetCard,in:Capsule());AccountPrimaryButton(title:"Criar grupo"){onAdd(CommunityGroup(title:title,preview:"Grupo criado na comunidade.",date:"Hoje",members:1,joined:true,icon:picture,photoJPEG:pictureJPEG));dismiss()}.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).opacity(title.isEmpty ? 0.5:1)}
        else{PixelSearchField(text:$search,placeholder:"Pesquisar grupos",glass:true);ScrollView{AccountCard(sheet:true){ForEach(groups){g in Button{onAdd(communityGroupFromChat(g));dismiss()}label:{HStack(spacing:12){Avatar(initials:g.initials,color:g.color,size:40);Text(g.title).lineLimit(1).truncationMode(.tail);Spacer(minLength:4);Image(systemName:"chevron.right").foregroundStyle(pixelMuted)}.padding(14)}.buttonStyle(.plain);if g.id != groups.last?.id{AccountDivider(leading:70)}}}}.scrollIndicators(.hidden);if groups.isEmpty{ContentUnavailableView("Nenhum grupo disponível",systemImage:"person.2")}}
        AccountNote(text:"Grupos locais de demonstração. Nenhum membro será convidado.");Spacer(minLength:0)
    }.padding(16).background(accountSheetBackground).presentationCornerRadius(38).presentationDetents(step==0 ? [.height(300),.large]:[.large]).sheet(isPresented:$choosePicture){CommunityPicturePicker{icon,data in picture=icon;pictureJPEG=data;choosePicture=false}}}
}
private struct CommunityInfoDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Binding var community:PixelCommunityDemo
    @Environment(\.dismiss) private var dismiss
    var onLeave:()->Void
    @State private var edit=false
    @State private var invite=false
    @State private var notifications=true
    @State private var name=""
    @State private var description=""
    @State private var picture=false
    var body:some View{VStack(spacing:0){
        AccountHeader(title:"Dados da comunidade",left:.close,action:{dismiss()}){if community.admin{AccountPill(text:"Editar"){name=community.title;description=community.description;edit=true}}}.padding(.top,12)
        ScrollView{VStack(spacing:20){
            CommunityAvatar(icon:community.icon,square:true,size:112,photoJPEG:community.photoJPEG).padding(.top,16)
            VStack(spacing:5){Text(community.title).font(.system(size:27,weight:.bold));Text("Comunidade · \(community.groups.count) grupos").foregroundStyle(pixelMuted)}.multilineTextAlignment(.center)
            AccountCard(sheet:true){Text(community.description).font(.system(size:17)).padding(20).frame(maxWidth:.infinity,alignment:.leading)}
            AccountCard(sheet:true){AccountToggle(title:"Receber notificações",value:$notifications);AccountDivider();Button{invite=true}label:{AccountRow(title:"Convidar participantes",icon:.people,color:pixelGreen)}.buttonStyle(.plain)}
            AccountCard(sheet:true){AccountRow(title:"Grupos da comunidade",value:"\(community.groups.count)",arrow:false);AccountDivider();AccountRow(title:"Membros",value:"\(community.memberCount)",arrow:false)}
            Button(action:onLeave){AccountCard(sheet:true){AccountRow(title:"Sair da comunidade",icon:.exit,arrow:false,color:.red)}}.buttonStyle(.plain)
            AccountNote(text:"Todos os dados e convites desta comunidade são fictícios.")
        }.padding(16)}.scrollIndicators(.hidden)
    }.background(accountSheetBackground).presentationCornerRadius(38).sheet(isPresented:$edit){VStack(spacing:18){AccountHeader(title:"Editar comunidade",left:.close,action:{edit=false}){AccountPill(text:"Salvar",color:pixelGreen){if !name.isEmpty{community.title=name;community.description=description};edit=false}};Button{picture=true}label:{CommunityAvatar(icon:community.icon,square:true,size:95,photoJPEG:community.photoJPEG)}.buttonStyle(.plain);AccountCard(sheet:true){TextField("Nome",text:$name).padding(18);AccountDivider();TextField("Descrição",text:$description,axis:.vertical).padding(18)};Spacer()}.padding(16).background(accountSheetBackground).sheet(isPresented:$picture){CommunityPicturePicker{icon,data in community.icon=icon;community.photoJPEG=data;picture=false}}}
        .sheet(isPresented:$invite){VStack(spacing:16){AccountHeader(title:"Convidar participantes",left:.close,action:{invite=false}){EmptyView()};Image(systemName:"link.circle.fill").font(.system(size:65)).foregroundStyle(pixelGreen);Text("pixel.example/comunidade/demo").foregroundStyle(pixelGreen);ShareLink(item:"Pixel — convite de demonstração, não funciona: pixel.example/comunidade/demo"){Text("Compartilhar link").foregroundStyle(pixelGreen)};AccountNote(text:"Nenhum convite real será enviado.",centered:true);Spacer()}.padding(16).background(accountSheetBackground).presentationDetents([.medium])}
    }
}

// Entry from Nova conversa reuses the same local community creation data.
struct CommunitiesCreationEntry:View{
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.communities.demo.v1") private var data=Data()
    @State private var stage=0
    var body:some View{Group{if stage==0{CommunityIntroDemo{stage=1}}else{CommunityCreateDemo{item in var all=(try? JSONDecoder().decode([PixelCommunityDemo].self,from:data)) ?? communityExamples;all.insert(item,at:0);if let d=try? JSONEncoder().encode(all){data=d};dismiss()}}}}
}


// Entry from a group's details: create a community around existing groups.
// The selected group IDs are linked in the same persisted community data;
// no replacement conversation is created.
struct GroupAddToCommunityFlow:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.communities.demo.v1") private var data=Data()
    let groupID:UUID
    @State private var stage=0
    private var canAttach:Bool{
        guard let chat=model.chat(groupID),chat.group,chat.communityID==nil else{return false}
        let all=(try? JSONDecoder().decode([PixelCommunityDemo].self,from:data)) ?? communityExamples
        return !all.contains{$0.groups.contains(where:{$0.chatID==groupID})}
    }
    var body:some View{
        Group{
            if stage==0 {
                if canAttach{CommunityIntroDemo{stage=1}}
                else{
                    VStack{
                        AccountHeader(title:"Adicionar à comunidade",left:.close,action:{dismiss()}){EmptyView()}.padding(.top,16)
                        Spacer(minLength:8)
                        ContentUnavailableView("Grupo indisponível",systemImage:"person.3",description:Text("Este grupo já faz parte de uma comunidade ou não está mais disponível."))
                        Spacer()
                    }.background(accountSheetBackground).presentationDetents([.medium,.large]).presentationCornerRadius(38)
                }
            } else {
                CommunityCreateDemo(sourceGroupID:groupID,onCreate:save)
            }
        }
    }
    private func save(_ item:PixelCommunityDemo){
        var all=(try? JSONDecoder().decode([PixelCommunityDemo].self,from:data)) ?? communityExamples
        let alreadyLinked=Set(all.flatMap{$0.groups.compactMap(\.chatID)})
        var community=item
        community.groups.removeAll{group in
            guard let id=group.chatID else{return false}
            guard let chat=model.chat(id),chat.group,chat.communityID==nil else{return true}
            return alreadyLinked.contains(id)
        }
        all.insert(community,at:0)
        guard let encoded=try? JSONEncoder().encode(all) else{return}
        data=encoded
        for group in community.groups{
            guard let id=group.chatID,let chat=model.chat(id) else{continue}
            var prefs=chat.groupPreferences ?? DemoGroupPreferences()
            prefs.communityName=community.title
            prefs.communityMemberCount=group.memberCountKnown == false ? nil:group.members
            prefs.announcement=false
            model.setGroupPreferences(id,prefs)
            model.setCommunity(id,communityID:community.id)
        }
    }
}
