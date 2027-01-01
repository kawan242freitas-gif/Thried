import SwiftUI
import Foundation

// Existing group membership editor. All participants and invitations belong
// to the local demonstration. No system contacts or network calls are used.
struct GroupAddMembersView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let id: UUID
    @State private var search = ""
    @State private var selection = Set<UUID>()
    @State private var showNewContact = false
    @State private var showInvite = false
    @State private var activeIndex: String?
    @State private var memberHeaderHeight: CGFloat = 129
    @State private var memberScrollOffset: CGFloat = 0
    private let indexLetters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#").map(String.init)
    private let maximum = 1499

    private var preferences: DemoGroupPreferences { model.chat(id)?.groupPreferences ?? DemoGroupPreferences() }
    private var existing: Set<UUID> { Set(preferences.members) }

    // The community count includes "Você"; the selectable capacity excludes
    // that one user. Already stored IDs are counted once and never re-added.
    private func otherMemberCount(_ p: DemoGroupPreferences) -> Int {
        max(Set(p.members).count, max(0,(p.communityMemberCount ?? 1)-1))
    }
    private var available: Int { max(0,maximum-otherMemberCount(preferences)) }
    private var people: [Conversation] {
        model.conversations.filter{
            $0.isPerson && !$0.isUnknownSender && !$0.title.hasPrefix("Minhas notas") &&
            ($0.blocked != true || existing.contains($0.id))
        }
    }
    private var eligible: [Conversation] { people.filter{ !existing.contains($0.id) && $0.blocked != true } }
    private var selected: [Conversation] { eligible.filter{selection.contains($0.id)} }
    private var searchActive: Bool { !search.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }

    private func normalized(_ value: String) -> String {
        value.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR"))
    }
    private func letter(for contact: Conversation) -> String {
        let text=normalized(contact.title.trimmingCharacters(in:.whitespacesAndNewlines)).uppercased()
        guard let char=text.first,indexLetters.contains(String(char)),char != "#" else{return "#"}
        return String(char)
    }
    private func matches(_ contact: Conversation) -> Bool {
        guard searchActive else { return true }
        let query=search.trimmingCharacters(in:.whitespacesAndNewlines)
        let folded=normalized(query)
        let handle=normalized(query.hasPrefix("@") ? String(query.dropFirst()):query)
        if normalized(contact.title).contains(folded) { return true }
        if let username=contact.username, !handle.isEmpty,
           normalized(username).trimmingCharacters(in:CharacterSet(charactersIn:"@")).contains(handle) { return true }
        if let phone=contact.phone {
            if normalized(phone).contains(folded) { return true }
            let digits=query.filter(\.isNumber)
            if !digits.isEmpty && query.allSatisfy({$0.isNumber || "+()- .".contains($0)}) {
                return phone.filter(\.isNumber).contains(digits)
            }
        }
        return false
    }
    private var sortedContacts: [Conversation] {
        people.filter(matches).sorted{
            let comparison=$0.title.localizedStandardCompare($1.title)
            return comparison == .orderedSame ? $0.id.uuidString < $1.id.uuidString:comparison == .orderedAscending
        }
    }
    private var sections: [(letter:String,contacts:[Conversation])] {
        let grouped=Dictionary(grouping:sortedContacts,by:{letter(for:$0)})
        return indexLetters.compactMap{letter in
            guard let rows=grouped[letter],!rows.isEmpty else{return nil}
            return (letter:letter,contacts:rows)
        }
    }
    private var frequent: [Conversation] {
        Array(eligible.filter{!$0.messages.isEmpty}.sorted{
            let a=$0.lastActivityAt ?? $0.messages.last?.date ?? .distantPast
            let b=$1.lastActivityAt ?? $1.messages.last?.date ?? .distantPast
            return a==b ? $0.title.localizedStandardCompare($1.title) == .orderedAscending:a>b
        }.prefix(8))
    }

    var body: some View {
        ZStack(alignment:.top) {
            ScrollViewReader { reader in
                ZStack(alignment:.trailing) {
                    ScrollView {
                        VStack(spacing:0) {
                            Color.clear.frame(height:0)
                                .background{GeometryReader{g in
                                    Color.clear.preference(key:PixelOffsetKey.self,value:memberHeaderHeight-g.frame(in:.named("group-add-members-scroll")).minY)
                                }}
                            LazyVStack(alignment:.leading,spacing:24) {
                                if !selected.isEmpty { selectedBadges }
                                if !searchActive {
                                    actionCard
                                    if !frequent.isEmpty { contactSection("Contatos frequentes",rows:frequent) }
                                }
                                ForEach(sections,id:\.letter) { section in
                                    contactSection(section.letter,rows:section.contacts).id(section.letter)
                                }
                                if sortedContacts.isEmpty {
                                    ContentUnavailableView("Nenhum contato",systemImage:"person.crop.circle.badge.questionmark")
                                        .frame(maxWidth:.infinity)
                                }
                            }
                            .padding(.leading,16).padding(.trailing,25).padding(.bottom,30)
                        }
                    }
                    .coordinateSpace(name:"group-add-members-scroll")
                    // Insets reserve the starting position and index jump target
                    // without clipping scrolling rows at the header's lower edge.
                    .contentMargins(.top,memberHeaderHeight,for:.scrollContent)
                    .modifier(PixelAccountScrollTracking(offset:$memberScrollOffset))
                    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                    if !searchActive && !sections.isEmpty {
                        alphabetIndex(reader).padding(.top,memberHeaderHeight)
                    }
                }
            }
            VStack(spacing:0) {
                header
                PixelSearchField(text:$search,placeholder:"Nome, telefone ou @usuário",glass:true)
                    .padding(.horizontal,16).padding(.bottom,13)
            }
            .background{GeometryReader{g in
                Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)
            }}
            .background{PixelScrollHeaderBackdrop(offset:memberScrollOffset,base:accountSheetBackground)}
            .zIndex(1)
        }
        .onPreferenceChange(AccountHeaderHeightKey.self){memberHeaderHeight=$0}
        .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
            .sheet(isPresented:$showNewContact) {
                NewContactForm(existingID:nil,onSave:{ uuid in
                    showNewContact=false
                    if let contact=model.chat(uuid),!existing.contains(uuid),contact.blocked != true,
                       selected.count < available { selection.insert(uuid) }
                })
            }
            .sheet(isPresented:$showInvite){PixelNavigationStack{GroupInviteView(id:id)}}
            .onChange(of:model.chat(id) == nil) { _,gone in if gone { dismiss() } }
    }

    private var header: some View {
        ZStack {
            VStack(spacing:2) {
                Text("Adicionar membros").font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.72)
                Text("\(selected.count)/\(formatted(available))")
                    .font(.system(size:11)).foregroundStyle(pixelMuted)
                    .accessibilityLabel("\(selected.count) selecionados, \(available) vagas disponíveis")
            }.padding(.horizontal,96).frame(maxWidth:.infinity)
            HStack {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
                Spacer(minLength:8)
                Button(action:addMembers) {
                    Text("Adicionar").font(.system(size:16,weight:.semibold))
                        .foregroundStyle(selected.isEmpty ? pixelMuted:.black)
                        .padding(.horizontal,15).frame(minHeight:44)
                        .background(selected.isEmpty ? pixelSurface(0.20):accent,in:Capsule())
                }.buttonStyle(.plain).disabled(selected.isEmpty || selected.count>available)
            }
        }.padding(.horizontal,16).padding(.vertical,14)
    }
    private func formatted(_ value:Int)->String {
        let formatter=NumberFormatter()
        formatter.locale=Locale(identifier:"pt_BR")
        formatter.numberStyle = .decimal
        return formatter.string(from:NSNumber(value:value)) ?? String(value)
    }

    private var actionCard: some View {
        AccountCard(sheet:true) {
            actionRow("Novo contato",icon:.contact) { showNewContact=true }
            AccountDivider(leading:72)
            actionRow("Convidar via link ou QR code",icon:.link) { showInvite=true }
        }
    }
    private func actionRow(_ title:String,icon:GroupAddMemberGlyph.Kind,action:@escaping()->Void)->some View {
        Button(action:action) {
            HStack(spacing:14) {
                Image(icon == .contact ? "GroupPNGNewContact" : "GroupPNGInvite")
                    .renderingMode(.template).foregroundStyle(accent)
                    .frame(width:40,height:40)
                    .offset(x:icon == .contact ? 5.33 : 2.83)
                    .accessibilityHidden(true)
                Text(title).font(.body).foregroundStyle(accent).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
            }.padding(.horizontal,17).padding(.vertical,7).frame(minHeight:52).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var selectedBadges: some View {
        ScrollView(.horizontal) {
            HStack(spacing:10) {
                ForEach(selected) { contact in
                    Button{selection.remove(contact.id)}label:{
                        VStack(spacing:6){
                            Avatar(initials:contact.initials,color:contact.color,size:54)
                                .overlay(alignment:.topTrailing){
                                    AccountGlyph(icon:.close,color:.white,size:11).frame(width:20,height:20)
                                        .background(Color(white:0.40),in:Circle()).offset(x:3,y:-2)
                                }
                            Text(contact.title).font(.caption).lineLimit(1).frame(width:70)
                        }.frame(width:70).frame(minHeight:80)
                    }.buttonStyle(.plain).accessibilityLabel("Remover "+contact.title)
                }
            }.padding(14)
        }.scrollIndicators(.hidden).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
    }
    private func contactSection(_ title:String,rows:[Conversation])->some View {
        VStack(alignment:.leading,spacing:0) {
            AccountSectionLabel(title:title).accessibilityAddTraits(.isHeader)
            AccountCard(sheet:true) {
                ForEach(rows) { contact in
                    contactRow(contact)
                    if contact.id != rows.last?.id { AccountDivider(leading:72) }
                }
            }
        }
    }
    private func contactRow(_ contact:Conversation)->some View {
        let added=existing.contains(contact.id)
        let checked=selection.contains(contact.id)
        let atLimit=selected.count>=available && !checked
        return Button {
            if checked {selection.remove(contact.id)}
            else if !added && !atLimit {selection.insert(contact.id)}
        } label:{
            HStack(spacing:14) {
                Avatar(initials:contact.initials,color:contact.color,size:41).opacity(added ? 0.62:1)
                VStack(alignment:.leading,spacing:3) {
                    Text(contact.title).font(.body.weight(.semibold)).foregroundStyle(added ? pixelMuted:pixelInk)
                        .lineLimit(1).truncationMode(.tail)
                    if added {
                        Text("Já adicionado ao grupo").font(.footnote).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
                    } else if let phone=contact.phone,!phone.isEmpty {
                        Text(phone).font(.footnote).foregroundStyle(pixelMuted).lineLimit(1)
                    } else if let username=contact.username,!username.isEmpty {
                        Text(username.hasPrefix("@") ? username:"@"+username).font(.footnote).foregroundStyle(pixelMuted).lineLimit(1)
                    }
                }
                Spacer(minLength:4)
                ZStack {
                    if added || checked {
                        Circle().fill(added ? pixelSurface(0.32):accent).frame(width:23,height:23)
                        AccountGlyph(icon:.check,color:added ? pixelMuted:.black,size:14)
                    }else{
                        Circle().strokeBorder(pixelMuted.opacity(0.72),lineWidth:1.4).frame(width:23,height:23)
                    }
                }.frame(width:26,height:26).accessibilityHidden(true)
            }.padding(.horizontal,17).padding(.vertical,7).frame(minHeight:51).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .disabled(added || atLimit)
            .accessibilityLabel(contact.title)
            .accessibilityValue(added ? "Já adicionado ao grupo":checked ? "Selecionado":atLimit ? "Limite atingido":"Não selecionado")
    }
    private func alphabetIndex(_ reader:ScrollViewProxy)->some View {
        GeometryReader { geo in
            let height=min(15,max(1,geo.size.height/CGFloat(indexLetters.count)))
            let availableLetters=Set(sections.map(\.letter))
            let fullHeight=height*CGFloat(indexLetters.count)
            VStack(spacing:0) {
                ForEach(indexLetters,id:\.self) { letter in
                    Text(letter).font(.system(size:10,weight:activeIndex==letter ? .bold:.semibold))
                        .foregroundStyle(availableLetters.contains(letter) ? accent:pixelMuted.opacity(0.58))
                        .frame(width:20,height:height)
                }
            }.frame(width:20,height:fullHeight)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{ value in
                    let idx=min(indexLetters.count-1,max(0,Int(value.location.y/height)))
                    let letter=indexLetters[idx]
                    guard activeIndex != letter else{return}
                    activeIndex=letter
                    if availableLetters.contains(letter) {
                        // Immediate scrolling follows the finger. Repeated spring
                        // animations would lag behind an index drag.
                        reader.scrollTo(letter,anchor:.top)
                    }
                }.onEnded{_ in activeIndex=nil})
                .frame(maxHeight:.infinity,alignment:.center)
        }.frame(width:22).padding(.trailing,1).accessibilityHidden(true)
    }
    private func addMembers() {
        guard let group=model.chat(id),group.group else{return}
        var p=group.groupPreferences ?? DemoGroupPreferences()
        let capacity=max(0,maximum-otherMemberCount(p))
        let previous=Set(p.members)
        let candidates=model.conversations.filter{
            selection.contains($0.id) && !$0.group && !$0.isUnknownSender &&
            !$0.title.hasPrefix("Minhas notas") && $0.blocked != true && !previous.contains($0.id)
        }
        let added=Array(candidates.prefix(capacity)).map(\.id)
        guard !added.isEmpty else{return}
        // Preserve the previous order while deduplicating existing and new IDs.
        var unique=Set<UUID>()
        p.members=(p.members+added).filter{unique.insert($0).inserted}
        if let count=p.communityMemberCount {
            p.communityMemberCount=max(count+added.count,p.members.count+1)
        }else if p.membersKnown != false {
            p.membersKnown=true
        }
        model.setGroupPreferences(id,p)
        dismiss()
    }
}

private enum GroupAddMemberGlyph { enum Kind { case contact, link } }
