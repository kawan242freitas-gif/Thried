import SwiftUI

// Search is scoped to known members of this local demonstration group.
struct GroupMemberSearchView: View {
    let id: UUID
    var onMember: (UUID) -> Void

    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var search = ""
    @State private var add = false
    @State private var invite = false

    private let contentInset: CGFloat = 16
    private let indexReserve: CGFloat = 18

    private var prefs: DemoGroupPreferences { model.chat(id)?.groupPreferences ?? DemoGroupPreferences() }
    private var allMembers: [Conversation] {
        model.conversations.filter { prefs.members.contains($0.id) && !$0.group }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    private var filtered: [Conversation] {
        allMembers.filter {
            search.isEmpty || $0.title.localizedStandardContains(search) ||
            ($0.phone ?? "").localizedStandardContains(search) ||
            ($0.username ?? "").localizedStandardContains(search)
        }
    }
    private func firstLetter(_ value: String) -> String {
        let upper = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).uppercased()
        let letter = String(upper.prefix(1))
        return "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains(letter) && !letter.isEmpty ? letter : "#"
    }
    private var letters: [String] { Array(Set(filtered.map { firstLetter($0.title) })).sorted { a, b in a != "#" && (b == "#" || a < b) } }

    var body: some View {
        VStack(spacing: 0) {
            AccountHeaderLayout {
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(spacing: 2) {
                    Text("Pesquisar membros").font(.headline)
                    Text("\(allMembers.count) \(allMembers.count == 1 ? "pessoa":"pessoas")")
                        .font(.caption).foregroundStyle(pixelMuted)
                }.multilineTextAlignment(.center)
                PixelRoundButton(icon: "xmark", label: "Fechar") { dismiss() }
            }
            .padding(.horizontal, 16).padding(.top, 14)

            PixelSearchField(text: $search, placeholder: "Nome, telefone ou @nomedeusuario", glass: true)
                .focused($focused).padding(.horizontal, contentInset).padding(.vertical, 12)

            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if search.isEmpty {
                            AccountCard(sheet: true) {
                                Button { focused = false; add = true } label: {
                                    AccountRow(title: "Adicionar membros", icon: .plus, arrow: false, color: accent)
                                }.buttonStyle(.plain)
                                AccountDivider(leading: 64)
                                Button { focused = false; invite = true } label: {
                                    AccountRow(title: "Convidar via link ou QR code", icon: .qr, arrow: false, color: accent)
                                }.buttonStyle(.plain)
                            }
                        }
                        ForEach(letters, id: \.self) { letter in
                            let people = filtered.filter { firstLetter($0.title) == letter }
                            VStack(spacing: 0) {
                                AccountSectionLabel(title: letter)
                                AccountCard(sheet: true) {
                                    ForEach(people) { member in
                                        Button {
                                            focused = false
                                            dismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onMember(member.id) }
                                        } label: {
                                            memberRow(member)
                                        }.buttonStyle(.plain)
                                        if member.id != people.last?.id { AccountDivider(leading: 72) }
                                    }
                                }
                            }.padding(.trailing, indexReserve).id(letter)
                        }
                        if filtered.isEmpty {
                            ContentUnavailableView(search.isEmpty ? "Nenhum membro disponível" : "Nenhum resultado", systemImage: "person.crop.circle")
                                .padding(.top, 18)
                        }
                    }.padding(.horizontal, contentInset).padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .trailing) {
                    // Disable letters without a result rather than scrolling to a nonexistent row.
                    if !letters.isEmpty {
                        ViewThatFits(in: .vertical) {
                            alphabet(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#").map(String.init), reader: reader)
                            alphabet(letters, reader: reader)
                        }.padding(.trailing, 5)
                    }
                }
            }
        }
        .background(accountSheetBackground)
        .presentationDetents([.large])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
        .task { await Task.yield(); focused = true }
        .sheet(isPresented: $add) { GroupAddMembersView(id: id) }
        .sheet(isPresented: $invite) { PixelNavigationStack { GroupInviteView(id: id) } }
    }

    private func memberRow(_ member: Conversation) -> some View {
        HStack(spacing: 12) {
            Avatar(initials: member.initials, color: member.color, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(member.title).font(.body.weight(.medium)).lineLimit(1)
                if let phone = member.phone, !phone.isEmpty {
                    Text(phone).font(.footnote).foregroundStyle(pixelMuted).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if prefs.adminIDs?.contains(member.id) == true {
                Text("Admin do grupo").font(.caption).foregroundStyle(pixelMuted).multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .frame(minHeight: 54).contentShape(Rectangle())
    }

    private func alphabet(_ values: [String], reader: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            ForEach(values, id: \.self) { letter in
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { reader.scrollTo(letter, anchor: .top) }
                } label: {
                    Text(letter).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(accent.opacity(letters.contains(letter) ? 1 : 0.35))
                        .frame(width: 22, height: 14)
                }.buttonStyle(.plain).disabled(!letters.contains(letter))
                    .accessibilityLabel("Letra " + letter)
            }
        }.accessibilityLabel("Índice de membros")
    }
}

struct GroupMemberActionSheet: View {
    let groupID: UUID
    let memberID: UUID
    var onChat: (UUID) -> Void
    var onDetails: (UUID) -> Void

    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var confirmation = false
    @State private var notice = ""
    @State private var callCameraPreview=false

    private var member: Conversation? { model.chat(memberID) }
    private var prefs: DemoGroupPreferences { model.chat(groupID)?.groupPreferences ?? DemoGroupPreferences() }
    private var isAdmin: Bool { prefs.adminIDs?.contains(memberID) == true }
    private var sheetHeight:CGFloat{member?.localVisibleRecado?.isActive(at:Date())==true ? 620:545}

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let member {
                    ZStack(alignment:.topTrailing){
                        VStack(spacing:0){
                            if let recado=member.localVisibleRecado{
                                PixelDeadlineView(deadline:recado.expiresAt){now in
                                    if recado.isActive(at:now){
                                        PixelProfileRecadoBadge(recado:recado)
                                    }else{Color.clear.frame(height:44)}
                                }
                            }else{Color.clear.frame(height:44)}
                            PixelContactStatusAvatar(chat:member,size:98)
                        }.frame(maxWidth:.infinity).padding(.horizontal,48)
                        PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}
                    }
                    VStack(spacing: 4) {
                        Text(member.title).font(.title2.bold()).multilineTextAlignment(.center)
                        if let phone = member.phone, !phone.isEmpty {
                            Text(phone).font(.subheadline).foregroundStyle(pixelMuted)
                        }
                    }
                    HStack(spacing: 10) {
                        tile("Conversar", icon: "bubble.left.fill") { open(onChat) }
                        tile("Ligar", icon: "phone.fill") { notice = "Ligação de voz" }
                        tile("Vídeo", icon: "video.fill") { callCameraPreview=true }
                    }
                    AccountCard(sheet: true) {
                        Button { notice = "Pix" } label: { AccountRow(title: "Pix", icon: .pix, arrow: false) }.buttonStyle(.plain)
                        AccountDivider(leading: 64)
                        Button { changeRole(member) } label: {
                            AccountRow(title: isAdmin ? "Remover como admin do grupo":"Promover a admin do grupo",
                                       icon: .people, arrow: false)
                        }.buttonStyle(.plain)
                        AccountDivider(leading: 64)
                        Button { open(onDetails) } label: { AccountRow(title: "Dados de " + member.title, icon: .lists, arrow: false) }.buttonStyle(.plain)
                    }
                    AccountCard(sheet: true) {
                        Button { confirmation = true } label: { AccountRow(title: "Remover do grupo", icon: .trash, arrow: false, color: .red) }
                            .buttonStyle(.plain)
                    }
                } else {
                    HStack{Spacer();PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}}
                    ContentUnavailableView("Contato indisponível", systemImage: "person.crop.circle.badge.questionmark")
                }
            }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(accountSheetBackground)
        .presentationDetents([.height(sheetHeight), .large]).pixelBottomSheetLayout([.height(sheetHeight), .large], grabber: false)
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
        .confirmationDialog("Remover \(member?.title ?? "membro") do grupo?", isPresented: $confirmation, titleVisibility: .visible) {
            Button("Remover", role: .destructive) { removeMember() }
            Button("Cancelar", role: .cancel) {}
        }
        .fullScreenCover(isPresented:$callCameraPreview){PixelCallCameraPreview(title:"Membro do grupo")}
        .alert(notice, isPresented: Binding(get: { !notice.isEmpty }, set: { if !$0 { notice = "" } })) {
            Button("OK") { notice = "" }
        } message: {
            Text(notice == "Pix" ? "Demonstração visual. Nenhum pagamento é efetuado." : "Demonstração local. Nenhuma ligação é realizada.")
        }
    }

    private func tile(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 9) {
                PixelControlGlyph(name: icon, size: 24, color: accent)
                Text(title).font(.footnote).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).frame(minHeight: 72)
            .background(accountSheetCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(.plain)
    }

    private func open(_ action: @escaping (UUID) -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { action(memberID) }
    }

    private func changeRole(_ member: Conversation) {
        var updated = prefs
        guard updated.members.contains(memberID) else { return }
        var admins = Set(updated.adminIDs ?? [])
        let promoting = !admins.contains(memberID)
        if promoting { admins.insert(memberID) } else { admins.remove(memberID) }
        updated.adminIDs = Array(admins)
        updated.memberChanges = (updated.memberChanges ?? []) + [member.title + (promoting ? " agora é admin do grupo." : " deixou de ser admin do grupo.")]
        model.setGroupPreferences(groupID, updated)
    }

    private func removeMember() {
        var updated = prefs
        guard updated.members.contains(memberID) else { dismiss(); return }
        updated.members.removeAll { $0 == memberID }
        updated.adminIDs = (updated.adminIDs ?? []).filter { $0 != memberID }
        updated.membersKnown = true
        if let count = updated.communityMemberCount { updated.communityMemberCount = max(1, count - 1) }
        updated.memberChanges = (updated.memberChanges ?? []) + [(member?.title ?? "Um membro") + " foi removido do grupo."]
        model.setGroupPreferences(groupID, updated)
        dismiss()
    }
}

struct GroupMemberTagSheet: View {
    let id: UUID
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.demo.avatar") private var avatar = 0
    @AppStorage("pixel.theme.wallpaper") private var wallpaper = 0
    @AppStorage("pixel.theme.photo") private var photo = Data()
    @AppStorage("pixel.theme.brightness") private var brightness = 0.15
    @AppStorage("pixel.theme.pattern") private var pattern = false
    @State private var tag = ""
    @State private var confirmDelete = false
    @State private var loadedTag=false
    @FocusState private var focused: Bool

    private var savedTag: String { model.chat(id)?.groupPreferences?.memberTag ?? "" }
    private var cleanTag: String { tag.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            AccountHeader(title: "Tag de membro", left: .close, leftLabel: "Fechar", action: { dismiss() }) {
                Button { save(cleanTag) } label: {
                    Image(systemName: "checkmark").font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(cleanTag.isEmpty ? pixelMuted : pixelAccentActionIconInk)
                        .frame(width: 44, height: 44)
                        .pixelGlass(Circle(), tint: cleanTag.isEmpty ? nil : accent, interactive: true)
                }
                .buttonStyle(.plain).disabled(cleanTag.isEmpty)
                .accessibilityLabel("Salvar tag")
            }.padding(.top, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(model.chat(id)?.title ?? "Grupo")
                        .font(.subheadline).foregroundStyle(pixelMuted)
                        .frame(maxWidth: .infinity, alignment: .center)

                    TextField("Adicione uma tag", text: $tag)
                        .font(.body)
                        .focused($focused)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 52)
                        .background(accountSheetCard, in: Capsule())
                        .contentShape(Capsule())
                        .submitLabel(.done)
                        .onSubmit{if !cleanTag.isEmpty{save(cleanTag)}}
                        .onChange(of: tag) { _, value in
                            if value.count > 30 { tag = String(value.prefix(30)) }
                        }
                        .accessibilityLabel("Tag de membro")
                    AccountNote(text: "Descreva sua função no grupo para que os membros possam ver sua tag ao lado do seu nome. Ela só se aplica a este grupo nesta demonstração.")

                    Text("Prévia").font(.headline).foregroundStyle(pixelMuted).padding(.leading, 16)
                    preview

                    if !savedTag.isEmpty {
                        AccountCard(sheet: true) {
                            Button { confirmDelete = true } label: {
                                AccountRow(title: "Apagar tag", icon: .trash, arrow: false, color: .red)
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(16)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }
        .background(accountSheetBackground)
        .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .modifier(PixelTextEditorFocusScope())
        .task{
            if !loadedTag{tag=savedTag;loadedTag=true}
            do{try await Task.sleep(for:.milliseconds(340))}catch{return}
            guard !Task.isCancelled,!confirmDelete else{return}
            focused=true
        }
        .confirmationDialog("Apagar a tag de membro?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Apagar", role: .destructive) { save("") }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private var preview: some View {
        ZStack(alignment: .leading) {
            PixelWallpaper(choice: wallpaper, imageData: photo, brightness: brightness, pattern: pattern)
            HStack(alignment: .top, spacing: 9) {
                Avatar(initials: pixelProfileInitials(model.profile.name), color: max(0, avatar) % 5, size: 37)
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.profile.name).font(.caption.weight(.semibold)).foregroundStyle(accent)
                    if !cleanTag.isEmpty {
                        Text(cleanTag).font(.caption2).foregroundStyle(pixelMuted).lineLimit(2)
                    }
                    Text("Olá, pessoal!").font(.body).foregroundStyle(pixelInk)
                    Text("12:00").font(.caption2).foregroundStyle(pixelMuted).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.leading, 15).padding(.trailing, 11).padding(.vertical, 10)
                .frame(maxWidth: 190, alignment: .leading)
                .background(receivedColor, in: ChatBubbleShape(mine: false, tail: true))
                Spacer(minLength: 0)
            }.padding(16)
        }.frame(minHeight: 156).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func save(_ value: String) {
        var prefs = model.chat(id)?.groupPreferences ?? DemoGroupPreferences()
        prefs.memberTag = value.isEmpty ? nil : value
        model.setGroupPreferences(id, prefs)
        dismiss()
    }
}
