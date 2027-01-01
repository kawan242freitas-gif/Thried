import SwiftUI
import UIKit
import PhotosUI
import ImageIO

@MainActor final class PixelMarketplaceStore: ObservableObject {
    @Published private(set) var catalog = PixelMarketplaceCatalog.demo()
    @Published var issue: String? = nil
    private let persistence: PixelMarketplacePersistence
    private var usable = true

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        persistence = .init(url: base.appendingPathComponent("Thried/marketplace-v1.json"))
        do { catalog = try persistence.load() }
        catch {
            usable = false
            catalog = .init(listings: [])
            issue = "Não foi possível carregar os anúncios. Seus dados foram preservados."
        }
    }

    func item(_ id: UUID) -> PixelMarketplaceListing? { catalog.listings.first { $0.id == id } }

    @discardableResult private func mutate(_ action: (inout PixelMarketplaceCatalog) -> Bool) -> Bool {
        guard usable else { issue = "O armazenamento do Marketplace está indisponível."; return false }
        var next = catalog
        guard action(&next) else { issue = "Confira os dados do anúncio e o limite de armazenamento."; return false }
        do {
            try persistence.save(next)
            catalog = next
            return true
        } catch {
            issue = "Não foi possível salvar a alteração. Os anúncios anteriores foram preservados."
            return false
        }
    }

    func publish(_ listing: PixelMarketplaceListing) -> Bool { mutate { $0.publish(listing) } }
    func edit(_ listing: PixelMarketplaceListing) -> Bool { mutate { $0.edit(listing) } }
    func toggleSaved(_ id: UUID) { mutate { $0.toggleSaved(id) } }
    func setSold(_ id: UUID, _ sold: Bool) { mutate { $0.setSold(id, sold) } }
    func remove(_ id: UUID) -> Bool { mutate { $0.remove(id) } }
}

private struct PixelMarketplacePhoto: View {
    let listing: PixelMarketplaceListing
    var index = 0
    var body: some View {
        GeometryReader { geo in
            Group {
                if listing.photos.indices.contains(index), let image = UIImage(data: listing.photos[index]) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let sample = listing.demoAsset, let image = UIImage(named: "MarketplaceDemo\(sample)") {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack { pixelSurface(0.12); Image(systemName: "photo").font(.system(size: 30)).foregroundStyle(pixelMuted) }
                }
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }.accessibilityLabel("Foto de " + listing.title)
    }
}

private struct PixelMarketplaceHeaderHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 44
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct PixelMarketplaceView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.pixelAccent) private var accent
    @StateObject private var store = PixelMarketplaceStore()
    @State private var search = ""
    @State private var scrollOffset: CGFloat = 0
    @State private var scrollState = PixelMarketplaceScrollState()
    @GestureState private var marketplaceDragging=false
    @AppStorage("pixel.marketplace.layout.grid") private var showGrid=false
    @State private var headerTitleHeight: CGFloat = 44
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var tabBarIntent = PixelTabBarIntent()
    @State private var rootReturning = false
    @State private var category: PixelMarketplaceCategory?
    @State private var condition: PixelMarketplaceCondition?
    @State private var cheapest = false
    @State private var selected: UUID?
    @State private var showMine = false
    @State private var editor: PixelMarketplaceListing?
    @AppStorage("pixel.marketplace.ownerID") private var ownerID = ""

    private var visible: [PixelMarketplaceListing] {
        store.catalog.explore(query: search, category: category, condition: condition, cheapest: cheapest)
    }

    private var rootVisible: Bool { selected == nil && !showMine && editor == nil }
    // The search strip responds only to a deliberate drag, never an
    // elastic rebound or geometry change. Its reserved space animates with
    // the strip so there is no blank gap beneath the fixed title.
    private var searchStripHeight: CGFloat {
        scrollState.collapsed && !searchFocused ? 0 : 54
    }
    private var returnEligible: Bool { editor == nil && !searchFocused }

    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            ZStack(alignment: .top) {
                pixelBackground.ignoresSafeArea(.container)
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: top + headerTitleHeight + searchStripHeight + 16)
                            .background {
                                GeometryReader { g in
                                    Color.clear.preference(key: PixelOffsetKey.self, value: -g.frame(in: .named("marketplace-scroll")).minY)
                                }
                            }
                        LazyVStack(spacing: 12) {
                            HStack {
                                Text(cheapest ? "Menores preços" : "Anúncios recentes").font(.headline)
                                Spacer()
                                Button{
                                    withAnimation(reduceMotion ? nil:.easeInOut(duration:0.22)){showGrid.toggle()}
                                }label:{
                                    Image(systemName:showGrid ? "square.grid.2x2.fill":"list.bullet")
                                        .font(.system(size:18,weight:.medium)).foregroundStyle(pixelMuted)
                                        .frame(width:44,height:32).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(showGrid ? "Alternar para lista":"Alternar para vitrine")
                                    .accessibilityValue(showGrid ? "Vitrine":"Lista")
                            }.padding(.top, 7).padding(.bottom, 2)
                            if visible.isEmpty {
                                ContentUnavailableView("Nenhum anúncio encontrado", systemImage: "bag", description: Text("Tente outra busca ou altere os filtros."))
                                    .padding(.top, 30)
                            }
                            Group{
                                if showGrid{
                                    LazyVGrid(columns:[GridItem(.flexible(minimum:0),spacing:10),GridItem(.flexible(minimum:0),spacing:10)],spacing:12){
                                        ForEach(visible){listing in
                                            PixelMarketplaceGridCard(listing:listing,saved:store.catalog.saved.contains(listing.id),
                                                onOpen:{selected=listing.id},onSave:{store.toggleSaved(listing.id)})
                                        }
                                    }
                                }else{
                                    ForEach(visible) { listing in
                                        PixelMarketplaceRow(listing: listing, saved: store.catalog.saved.contains(listing.id),
                                            onOpen: { selected = listing.id }, onSave: { store.toggleSaved(listing.id) })
                                    }
                                }
                            }
                            .transition(reduceMotion ? .identity:.opacity)
                            AccountNote(text: "Marketplace de demonstração. Anúncios e conversas permanecem neste dispositivo. Não há pagamentos nem entrega real de mensagens.", centered: true)
                                .padding(.vertical, 14)
                        }.padding(.horizontal, 16).padding(.bottom, 24)
                    }
                    .frame(minHeight: geo.size.height + top + 54, alignment: .top)
                }
                .coordinateSpace(name: "marketplace-scroll")
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.always, axes: .vertical)
                .scrollDismissesKeyboard(.interactively)
                .modifier(PixelAccountScrollTracking(offset: $scrollOffset))
                .simultaneousGesture(DragGesture(minimumDistance:5)
                    .updating($marketplaceDragging){_,active,_ in active=true}
                    .onChanged{value in
                        withAnimation(reduceMotion ? nil:.easeOut(duration:0.20)){
                            scrollState.dragChanged(horizontal:value.translation.width,vertical:value.translation.height,searchFocused:searchFocused)
                        }
                    }.onEnded{_ in scrollState.endDrag()})
                VStack(spacing: 0) {
                    Color.clear.frame(height: top)
                    header
                }
                .background { PixelScrollHeaderBackdrop(offset: scrollOffset) }
                .zIndex(1)
            }
            .onPreferenceChange(PixelMarketplaceHeaderHeightKey.self) { headerTitleHeight = $0 }
            .ignoresSafeArea(.container, edges: .top)
        }
        .onChange(of: scrollOffset) { _, value in
            scrollState.update(value,searchFocused:searchFocused)
        }
        .onChange(of:marketplaceDragging){_,active in
            if !active{scrollState.endDrag()}
        }
        .onChange(of: searchFocused) { _, focused in
            if focused { scrollState.reveal() }
        }
        .background(PixelAccountTabBarAnchor(intent: tabBarIntent, rootVisible: rootVisible, allowReturn: returnEligible, returning: $rootReturning).frame(width: 0, height: 0))
        .background(pixelBackground.ignoresSafeArea(.container))
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(rootVisible || (rootReturning && returnEligible) ? .visible : .hidden, for: .tabBar)
        .navigationDestination(item: $selected) { id in
            PixelMarketplaceDetails(store: store, listingID: id)
                .toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showMine) {
            PixelMarketplaceCollectionView(store: store, makeDraft: { newDraft() })
                .toolbar(.hidden, for: .tabBar)
        }
        .sheet(item: $editor) { listing in
            PixelMarketplaceEditor(listing: listing, editing: false) { draft in store.publish(draft) }
        }
        .alert("Marketplace", isPresented: Binding(get: { store.issue != nil }, set: { if !$0 { store.issue = nil } })) {
            Button("OK", role: .cancel) { store.issue = nil }
        } message: { Text(store.issue ?? "") }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Marketplace").font(.system(size: 27, weight: .bold)).lineLimit(1).minimumScaleFactor(0.70)
                Spacer(minLength: 4)
                PixelRoundButton(icon: "bag", label: "Meus anúncios e salvos") { showMine = true }
                PixelRoundButton(icon: "plus", glyph: 25, tint: accent, label: "Novo anúncio") { newListing() }
            }
            .background { GeometryReader { g in Color.clear.preference(key: PixelMarketplaceHeaderHeightKey.self, value: g.size.height) } }
            HStack(spacing: 8) {
                PixelSearchField(text: $search, placeholder: "Buscar produtos").focused($searchFocused)
                Menu {
                    Section("Categoria") {
                        Button { category = nil } label: { filterLabel("Todas", selected: category == nil) }
                        ForEach(PixelMarketplaceCategory.allCases) { value in
                            Button { category = value } label: { filterLabel(value.rawValue, selected: category == value) }
                        }
                    }
                    Section("Condição") {
                        Button { condition = nil } label: { filterLabel("Todas", selected: condition == nil) }
                        ForEach(PixelMarketplaceCondition.allCases) { value in
                            Button { condition = value } label: { filterLabel(value.rawValue, selected: condition == value) }
                        }
                    }
                    Section("Ordenar") {
                        Button { cheapest = false } label: { filterLabel("Mais recentes", selected: !cheapest) }
                        Button { cheapest = true } label: { filterLabel("Menor preço", selected: cheapest) }
                    }
                    if category != nil || condition != nil || cheapest {
                        Button("Limpar filtros") { category = nil; condition = nil; cheapest = false }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(category != nil || condition != nil || cheapest ? accent : pixelInk)
                        .frame(width: 44, height: 44).pixelGlass(Circle(), interactive: true)
                }.accessibilityLabel("Filtrar anúncios")
            }
            .padding(.top, 10)
            .frame(height: searchStripHeight, alignment: .bottom)
            .clipped()
            .opacity(Double(searchStripHeight / 54))
            .allowsHitTesting(searchStripHeight >= 44)
            .accessibilityHidden(searchStripHeight < 44)
        }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
    }

    @ViewBuilder private func filterLabel(_ text: String, selected: Bool) -> some View {
        if selected { Label(text, systemImage: "checkmark") } else { Text(text) }
    }

    private func newListing() { editor = newDraft() }

    private func newDraft() -> PixelMarketplaceListing {
        let id = UUID(uuidString: ownerID) ?? UUID()
        if ownerID != id.uuidString { ownerID = id.uuidString }
        return PixelMarketplaceListing(sellerID: id, sellerName: model.profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Meu perfil" : model.profile.name, title: "", priceCents: 0,
                                         category: .other, condition: .used, description: "", isOwn: true)
    }
}

private struct PixelMarketplaceRow: View {
    @Environment(\.pixelAccent) private var accent
    let listing: PixelMarketplaceListing
    let saved: Bool
    let onOpen: () -> Void
    let onSave: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpen) {
                PixelMarketplacePhoto(listing: listing)
                    .frame(width: 110, height: 112).clipShape(RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).accessibilityLabel("Abrir anúncio de " + listing.title)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(listing.priceText).font(.system(size: 19, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    if !listing.isOwn {
                        Button(action: onSave) {
                            Image(systemName: saved ? "heart.fill" : "heart")
                                .font(.system(size: 19)).foregroundStyle(saved ? accent : pixelMuted)
                                .frame(width: 32, height: 28).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(saved ? "Remover dos salvos" : "Salvar anúncio")
                        .accessibilityAddTraits(saved ? .isSelected : [])
                    }
                }
                Text(listing.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                Text(listing.condition.rawValue).font(.caption).foregroundStyle(pixelMuted)
                Text(listing.sold ? "Vendido" : listing.isOwn ? "Meu anúncio" : listing.sellerName + " · Demonstração")
                    .font(.caption2).foregroundStyle(pixelMuted).lineLimit(1)
                Button(action: onOpen) {
                    Text("Ver anúncio").font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
                        .padding(.horizontal, 14).frame(minHeight: 28)
                        .background(accent.opacity(0.12), in: Capsule())
                }.buttonStyle(.plain).padding(.top, 2)
            }
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(pixelCard, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct PixelMarketplaceGridCard:View{
    @Environment(\.pixelAccent) private var accent
    let listing:PixelMarketplaceListing
    let saved:Bool
    let onOpen:()->Void
    let onSave:()->Void

    var body:some View{
        ZStack(alignment:.topTrailing){
            Button(action:onOpen){
                VStack(alignment:.leading,spacing:6){
                    PixelMarketplacePhoto(listing:listing)
                        .aspectRatio(1.06,contentMode:.fit)
                        .clipShape(RoundedRectangle(cornerRadius:14))
                    VStack(alignment:.leading,spacing:4){
                        Text(listing.priceText).font(.system(size:19,weight:.bold)).lineLimit(1).minimumScaleFactor(0.75)
                        Text(listing.title).font(.system(size:15,weight:.semibold)).lineLimit(2)
                            .frame(minHeight:36,alignment:.topLeading)
                        Text(listing.sold ? "Vendido":listing.condition.rawValue).font(.caption).foregroundStyle(pixelMuted).lineLimit(1)
                    }.padding(.horizontal,6).padding(.bottom,6)
                    .frame(maxWidth:.infinity,alignment:.leading)
                }.padding(5).frame(maxWidth:.infinity,alignment:.leading)
                    .background(pixelCard,in:RoundedRectangle(cornerRadius:18))
            }.buttonStyle(.plain)
                .accessibilityLabel("Ver anúncio de "+listing.title+", "+listing.priceText)
            if !listing.isOwn{
                Button(action:onSave){
                    Image(systemName:saved ? "heart.fill":"heart")
                        .font(.system(size:19,weight:.medium)).foregroundStyle(saved ? accent:pixelInk)
                        .frame(width:32,height:32)
                        .background(.regularMaterial,in:Circle())
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(saved ? "Remover dos salvos":"Salvar anúncio")
                    .accessibilityAddTraits(saved ? .isSelected:[])
                    .padding(.top,6).padding(.trailing,6)
            }
        }.frame(maxWidth:.infinity)
    }
}

private struct PixelMarketplaceCollectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @ObservedObject var store: PixelMarketplaceStore
    let makeDraft: () -> PixelMarketplaceListing
    @State private var editor: PixelMarketplaceListing?
    @State private var showSaved = false
    @State private var selected: UUID?

    private var listings: [PixelMarketplaceListing] {
        store.catalog.listings.filter { showSaved ? store.catalog.saved.contains($0.id) : $0.isOwn }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        AccountPage("Marketplace", right: {
            AccountCircleButton(icon: .plus, label: "Criar anúncio", tint: accent) { editor = makeDraft() }
        }) {
            Picker("Seção", selection: $showSaved) {
                Text("Meus anúncios").tag(false)
                Text("Salvos").tag(true)
            }.pickerStyle(.segmented).padding(.vertical, 12)
            if listings.isEmpty {
                ContentUnavailableView(showSaved ? "Nenhum anúncio salvo" : "Você ainda não tem anúncios",
                    systemImage: showSaved ? "heart" : "bag",
                    description: Text(showSaved ? "Toque no coração de um anúncio." : "Use o botão + para publicar um produto."))
                    .padding(.top, 30)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(listings) { listing in
                        PixelMarketplaceRow(listing: listing, saved: store.catalog.saved.contains(listing.id),
                            onOpen: { selected = listing.id }, onSave: { store.toggleSaved(listing.id) })
                    }
                }
            }
        }.navigationDestination(item: $selected) { id in PixelMarketplaceDetails(store: store, listingID: id) }
        .sheet(item: $editor) { listing in
            PixelMarketplaceEditor(listing: listing, editing: false) { draft in store.publish(draft) }
        }
        .alert("Marketplace", isPresented: Binding(get: { store.issue != nil }, set: { if !$0 { store.issue = nil } })) {
            Button("OK", role: .cancel) { store.issue = nil }
        } message: { Text(store.issue ?? "") }
    }
}

private struct PixelMarketplaceDetails: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @ObservedObject var store: PixelMarketplaceStore
    let listingID: UUID
    @State private var chatTarget: UUID?
    @State private var editDraft: PixelMarketplaceListing?
    @State private var confirmDelete = false
    @State private var photoIndex = 0
    @State private var localIssue: String?
    @State private var detailOffset: CGFloat = 0
    @State private var detailHeaderHeight: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            if let listing = store.item(listingID) {
                GeometryReader { geo in
                    let top = geo.safeAreaInsets.top
                    ZStack(alignment: .top) {
                        pixelBackground.ignoresSafeArea(.container)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                Color.clear.frame(height: top + detailHeaderHeight + 8)
                                    .background {
                                        GeometryReader { g in
                                            Color.clear.preference(key: PixelOffsetKey.self, value: -g.frame(in: .named("marketplace-detail-scroll")).minY)
                                        }
                                    }
                                VStack(alignment: .leading, spacing: 16) {
                                    let count = max(1, listing.photos.count)
                                    TabView(selection: $photoIndex) {
                                        ForEach(0..<count, id: \.self) { index in
                                            PixelMarketplacePhoto(listing: listing, index: index).tag(index)
                                        }
                                    }.tabViewStyle(.page(indexDisplayMode: count > 1 ? .automatic : .never))
                                        .frame(height: 292).clipShape(RoundedRectangle(cornerRadius: 21))
                                    Text(listing.priceText).font(.system(size: 31, weight: .bold))
                                    Text(listing.title).font(.title2.weight(.semibold))
                                    Text(listing.condition.rawValue + " · " + listing.category.rawValue + (listing.sold ? " · Vendido" : ""))
                                        .font(.subheadline).foregroundStyle(pixelMuted)
                                    AccountCard {
                                        HStack(spacing: 13) {
                                            Avatar(initials: pixelProfileInitials(listing.sellerName), color: 0, size: 43)
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(listing.sellerName).font(.headline)
                                                Text(listing.isOwn ? "Seu perfil" : "Vendedor de demonstração").font(.caption).foregroundStyle(pixelMuted)
                                            }
                                            Spacer()
                                        }.padding(14)
                                    }
                                    Text("Sobre o produto").font(.headline)
                                    Text(listing.description).font(.body).foregroundStyle(pixelMuted).fixedSize(horizontal: false, vertical: true)
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text("Negocie diretamente pelo chat.").font(.subheadline.weight(.semibold))
                                        Text("O Thried não processa pagamentos. Esta versão registra anúncios e mensagens apenas neste dispositivo.")
                                            .font(.caption).foregroundStyle(pixelMuted)
                                    }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                        .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                                    if listing.isOwn {
                                        AccountCard {
                                            Button { editDraft = listing } label: { AccountRow(title: "Editar anúncio", icon: .pencil) }.buttonStyle(.plain)
                                            AccountDivider()
                                            Button { store.setSold(listing.id, !listing.sold) } label: {
                                                AccountRow(title: listing.sold ? "Disponibilizar novamente" : "Marcar como vendido", icon: .check)
                                            }.buttonStyle(.plain)
                                            AccountDivider()
                                            Button { confirmDelete = true } label: { AccountRow(title: "Excluir anúncio", icon: .trash, color: .red) }.buttonStyle(.plain)
                                        }
                                    }
                                }.padding(16)
                            }
                        }
                        .coordinateSpace(name: "marketplace-detail-scroll")
                        .scrollIndicators(.hidden)
                        .scrollBounceBehavior(.always, axes: .vertical)
                        .modifier(PixelAccountScrollTracking(offset: $detailOffset))
                        VStack(spacing: 0) {
                            Color.clear.frame(height: top + 8)
                            AccountHeader(title: "Detalhes do anúncio", action: { dismiss() }) {
                                if !listing.isOwn {
                                    AccountCircleButton(icon: .heart, label: store.catalog.saved.contains(listing.id) ? "Remover dos salvos" : "Salvar anúncio",
                                        foreground: store.catalog.saved.contains(listing.id) ? accent : pixelInk) { store.toggleSaved(listing.id) }
                                }
                            }
                            .background { GeometryReader { g in Color.clear.preference(key: PixelMarketplaceHeaderHeightKey.self, value: g.size.height) } }
                        }
                        .background { PixelScrollHeaderBackdrop(offset: detailOffset) }
                        .zIndex(1)
                    }
                    .onPreferenceChange(PixelMarketplaceHeaderHeightKey.self) { detailHeaderHeight = $0 }
                    .ignoresSafeArea(.container, edges: .top)
                }
                if !listing.isOwn {
                    AccountPrimaryButton(title: listing.sold ? "Produto vendido" : "Conversar com vendedor", icon: .chat) {
                        if let id = model.marketplaceSellerConversation(id: listing.sellerID, name: listing.sellerName) { chatTarget = id }
                        else { localIssue = "A conversa está indisponível ou o vendedor está bloqueado." }
                    }.disabled(listing.sold).opacity(listing.sold ? 0.5 : 1).padding(.horizontal, 16).padding(.vertical, 10)
                }
            } else {
                AccountHeader(title: "Anúncio", action: { dismiss() }) { EmptyView() }
                ContentUnavailableView("Anúncio indisponível", systemImage: "bag")
            }
        }
        .background(pixelBackground.ignoresSafeArea(.container))
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationDestination(item: $chatTarget) { id in ChatView(id: id) }
        .sheet(item: $editDraft) { listing in
            PixelMarketplaceEditor(listing: listing, editing: true) { draft in store.edit(draft) }
        }
        .confirmationDialog("Excluir este anúncio?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Excluir anúncio", role: .destructive) { if store.remove(listingID) { dismiss() } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("O anúncio será removido apenas deste dispositivo.") }
        .alert("Marketplace", isPresented: Binding(get: { localIssue != nil || store.issue != nil }, set: { if !$0 { localIssue = nil; store.issue = nil } })) {
            Button("OK", role: .cancel) { localIssue = nil; store.issue = nil }
        } message: { Text(localIssue ?? store.issue ?? "") }
    }
}

private struct PixelMarketplaceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var draft: PixelMarketplaceListing
    @State private var price: String
    @State private var picks: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var photoIssue: String?
    @State private var photoTask: Task<Void, Never>?
    @State private var showPhotos = false
    let editing: Bool
    let onSave: (PixelMarketplaceListing) -> Bool

    init(listing: PixelMarketplaceListing, editing: Bool, onSave: @escaping (PixelMarketplaceListing) -> Bool) {
        _draft = State(initialValue: listing)
        _price = State(initialValue: editing ? String(format: "%d,%02d", listing.priceCents / 100, listing.priceCents % 100) : "")
        self.editing = editing
        self.onSave = onSave
    }

    private var prepared: PixelMarketplaceListing? {
        guard let cents = PixelMarketplaceListing.parsePrice(price) else { return nil }
        var value = draft
        value.title = value.title.trimmingCharacters(in: .whitespacesAndNewlines)
        value.description = value.description.trimmingCharacters(in: .whitespacesAndNewlines)
        value.priceCents = cents
        return value.validated ? value : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            AccountHeader(title: editing ? "Editar anúncio" : "Novo anúncio", left: .close, action: { dismiss() }) { EmptyView() }
                .padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text("Fotos do produto").font(.headline)
                    Text("Adicione até 3 fotos para mostrar os detalhes.").font(.caption).foregroundStyle(pixelMuted)
                    HStack(spacing: 10) {
                        ForEach(0..<PixelMarketplaceListing.photoLimit, id: \.self) { index in
                            if draft.photos.indices.contains(index), let image = UIImage(data: draft.photos[index]) {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: image).resizable().scaledToFill().frame(height: 102)
                                        .frame(maxWidth: .infinity).clipped().clipShape(RoundedRectangle(cornerRadius: 15))
                                    Button { draft.photos.remove(at: index) } label: {
                                        Image(systemName: "xmark.circle.fill").font(.title3)
                                            .foregroundStyle(.white, .black.opacity(0.7)).padding(5)
                                    }.buttonStyle(.plain).accessibilityLabel("Remover foto")
                                }.frame(maxWidth: .infinity)
                            } else {
                                Button { showPhotos = true } label: {
                                    VStack(spacing: 7) {
                                        Image(systemName: index == draft.photos.count ? "photo.on.rectangle" : "plus")
                                            .font(.title2)
                                        if index == draft.photos.count { Text("Adicionar").font(.caption.weight(.semibold)) }
                                    }.foregroundStyle(accent).frame(maxWidth: .infinity).frame(height: 102)
                                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
                                }.buttonStyle(.plain).disabled(loading)
                            }
                        }
                    }
                    if loading { ProgressView("Preparando fotos…").font(.caption) }
                    Text("Informações do anúncio").font(.headline).padding(.top, 4)
                    AccountCard(sheet: true) {
                        field("Título") {
                            TextField("Ex.: Fone Bluetooth", text: $draft.title)
                                .onChange(of: draft.title) { _, name in if name.count > PixelMarketplaceListing.titleLimit { draft.title = String(name.prefix(PixelMarketplaceListing.titleLimit)) } }
                        }
                        AccountDivider(leading: 14)
                        field("Preço") { TextField("R$ 0,00", text: $price).keyboardType(.decimalPad) }
                        AccountDivider(leading: 14)
                        field("Categoria") {
                            Picker("Categoria", selection: $draft.category) {
                                ForEach(PixelMarketplaceCategory.allCases) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.menu).labelsHidden()
                        }
                        AccountDivider(leading: 14)
                        field("Condição") {
                            Picker("Condição", selection: $draft.condition) {
                                ForEach(PixelMarketplaceCondition.allCases) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.menu).labelsHidden()
                        }
                    }
                    Text("Descrição").font(.headline)
                    TextField("Descreva o produto e seu estado.", text: $draft.description, axis: .vertical)
                        .lineLimit(4...8).padding(14).background(accountSheetCard, in: RoundedRectangle(cornerRadius: 16))
                        .onChange(of: draft.description) { _, value in if value.count > PixelMarketplaceListing.descriptionLimit { draft.description = String(value.prefix(PixelMarketplaceListing.descriptionLimit)) } }
                    AccountNote(text: "Sem pagamentos pelo app. Compradores poderão abrir o chat do vendedor. Nesta versão os anúncios são locais.", centered: false)
                }.padding(16)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            AccountPrimaryButton(title: editing ? "Salvar alterações" : "Publicar anúncio") {
                if let value = prepared, onSave(value) { dismiss() }
                else { photoIssue = "Confira os campos e o espaço disponível antes de publicar." }
            }.disabled(prepared == nil || loading).opacity(prepared == nil || loading ? 0.5 : 1)
                .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(accountSheetBackground.ignoresSafeArea(.container))
        .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .photosPicker(isPresented: $showPhotos, selection: $picks, maxSelectionCount: max(1, PixelMarketplaceListing.photoLimit - draft.photos.count), matching: .images)
        .onChange(of: picks) { _, values in if !values.isEmpty { load(values) } }
        .onDisappear { photoTask?.cancel() }
        .alert("Anúncio", isPresented: Binding(get: { photoIssue != nil }, set: { if !$0 { photoIssue = nil } })) {
            Button("OK", role: .cancel) { photoIssue = nil }
        } message: { Text(photoIssue ?? "") }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(pixelMuted)
            content().foregroundStyle(pixelInk)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
    }

    private func load(_ values: [PhotosPickerItem]) {
        photoTask?.cancel()
        loading = true
        photoTask = Task { @MainActor in
            defer { if !Task.isCancelled { loading = false; picks = [] } }
            for item in values {
                guard !Task.isCancelled, draft.photos.count < PixelMarketplaceListing.photoLimit else { return }
                do {
                    guard let raw = try await item.loadTransferable(type: Data.self),
                          let source = CGImageSourceCreateWithData(raw as CFData, nil),
                          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 1100
                          ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
                    let image = UIImage(cgImage: thumbnail)
                    var jpeg = image.jpegData(compressionQuality: 0.75)
                    if (jpeg?.count ?? Int.max) > PixelMarketplaceListing.maxPhotoBytes {
                        jpeg = image.jpegData(compressionQuality: 0.45)
                    }
                    guard let jpeg, !Task.isCancelled, jpeg.count <= PixelMarketplaceListing.maxPhotoBytes else {
                        throw CocoaError(.fileReadTooLarge)
                    }
                    draft.photos.append(jpeg)
                } catch {
                    if !Task.isCancelled { photoIssue = "Não foi possível adicionar uma das fotos. Tente outra imagem." }
                }
            }
        }
    }
}
