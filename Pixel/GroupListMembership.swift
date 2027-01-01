import SwiftUI

// Reference: 393 × 852pt, panel begins at about y=176 and reaches the
// lower safe area. A custom detent includes ~638pt of useful content;
// cap it at the real device maximum instead of forcing a short sheet.
private struct PixelListsIntroductionDetent:CustomPresentationDetent{
    static func height(in context:Context)->CGFloat?{
        min(context.maxDetentValue,max(638,context.maxDetentValue*0.84))
    }
}

/// A group can belong to any number of local custom lists. Standard filters
/// such as unread and groups remain automatic and are not modified here.
struct GroupListMembershipSheet: View {
    let id: UUID

    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.lists.groupIntroSeen") private var seenIntro = false
    @State private var chosen = Set<String>()
    @State private var createdList = false
    @State private var listsBeforeCreate = Set<String>()

    private var customLists: [PixelChatList] { model.chatLists.filter { !$0.standard } }

    var body: some View {
        Group {
            if !seenIntro {
                introduction
            } else if customLists.isEmpty {
                AccountNewListSheet(initialMembers: [id])
            } else {
                selector
            }
        }
        .background(accountSheetBackground)
        .presentationCornerRadius(38)
        .presentationDetents(seenIntro ? (customLists.isEmpty ? [.large] : [.medium, .large]) : [.custom(PixelListsIntroductionDetent.self)]).pixelBottomSheetLayout(seenIntro ? (customLists.isEmpty ? [.large] : [.medium, .large]) : [.groupIntro], grabber: false)
        .presentationDragIndicator(.hidden)
        .onAppear { loadSelection() }
        .onChange(of: model.chat(id) == nil) { _, missing in if missing { dismiss() } }
        .sheet(isPresented: $createdList, onDismiss: syncCreatedLists) {
            AccountNewListSheet(initialMembers: [id]).presentationDetents([.large])
        }
    }

    private var introduction: some View {
        VStack(spacing:0){
            HStack{
                Spacer()
                PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}
            }.padding(.horizontal,16).padding(.top,14)
                .fixedSize(horizontal:false,vertical:true)

            // On the reference phone the regular branch fits without any
            // ScrollView. Use compact spacing for smaller displays; a scroll
            // fallback is only for exceptional sizes/large accessibility text.
            ViewThatFits(in:.vertical){
                introContent(compact:false).fixedSize(horizontal:false,vertical:true)
                introContent(compact:true).fixedSize(horizontal:false,vertical:true)
                ScrollView{introContent(compact:true)}
                    .scrollIndicators(.hidden)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
            .padding(.horizontal,16)

            AccountPrimaryButton(title:"Continuar"){
                loadSelection()
                seenIntro=true
            }
            .padding(.horizontal,16).padding(.top,8).padding(.bottom,20)
            .fixedSize(horizontal:false,vertical:true)
        }
    }

    private func introContent(compact:Bool)->some View{
        VStack(spacing:compact ? 12:21){
            ListIllustration()
                .scaleEffect(compact ? 0.84:1)
                .frame(height:compact ? 85:115)
                .accessibilityHidden(true)
            Text("Organize suas conversas com as listas")
                .font(.system(.title,design:.default).weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,12)
            VStack(spacing:compact ? 12:20){
                introRow(icon:.lists,title:"Crie listas do seu jeito",detail:"Organize conversas individuais e grupos como preferir.")
                introRow(icon:.search,title:"Encontre conversas com facilidade",detail:"Filtre as conversas usando suas listas na parte de cima da aba Conversas.")
                introRow(icon:.lock,title:"Só você pode ver suas listas",detail:"Ninguém mais sabe quais conversas você adicionou.")
            }.padding(.horizontal,9)
        }.padding(.vertical,compact ? 4:10)
    }

    private func introRow(icon: AccountIcon, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            AccountGlyph(icon: icon, color: accent, size: 27).frame(width: 36, height: 35)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                Text(detail).font(.subheadline).foregroundStyle(pixelMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var selector: some View {
        VStack(spacing: 0) {
            AccountHeader(title: "Adicionar à lista", left: .close, leftLabel: "Cancelar", action: { dismiss() }) {
                AccountCircleButton(icon: .check, label: "Concluir", tint: accent, foreground:pixelAccentActionIconInk) { saveSelection() }
            }.padding(.top, 14)

            ScrollView {
                VStack(spacing: 20) {
                    if let group = model.chat(id) {
                        HStack(spacing: 12) {
                            Avatar(initials: group.initials, color: group.color, size: 44,photoJPEG:group.groupPreferences?.photoJPEG)
                            Text(group.title).font(.body.weight(.semibold)).lineLimit(2)
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 6)
                    }
                    AccountCard(sheet: true) {
                        ForEach(customLists) { list in
                            Button {
                                if chosen.contains(list.id) { chosen.remove(list.id) }
                                else { chosen.insert(list.id) }
                            } label: {
                                AccountChoiceRow(title: list.title, selected: chosen.contains(list.id))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(chosen.contains(list.id) ? .isSelected : [])
                            if list.id != customLists.last?.id { AccountDivider() }
                        }
                    }
                    AccountCard(sheet: true) {
                        Button { listsBeforeCreate = Set(customLists.map(\.id)); createdList = true } label: {
                            AccountRow(title: "Criar nova lista", icon: .plus, arrow: false, color: accent)
                        }.buttonStyle(.plain)
                    }
                    AccountNote(text: "Só você pode ver quem está incluído nas suas listas.")
                }
                .padding(16)
            }.scrollIndicators(.hidden)
        }
    }

    private func loadSelection() {
        chosen = Set(customLists.filter { $0.members.contains(id) }.map(\.id))
    }

    private func syncCreatedLists() {
        let available = Set(customLists.map(\.id))
        chosen.formIntersection(available)
        chosen.formUnion(customLists.filter {
            !listsBeforeCreate.contains($0.id) && $0.members.contains(id)
        }.map(\.id))
    }

    private func saveSelection() {
        guard model.chat(id) != nil else { dismiss(); return }
        for list in customLists {
            var members = Set(list.members)
            if chosen.contains(list.id) { members.insert(id) } else { members.remove(id) }
            model.updateListMembers(list.id, members: members)
        }
        dismiss()
    }
}
