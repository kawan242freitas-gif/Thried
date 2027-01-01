import SwiftUI
import UIKit
import Combine

// Unicode sequences rather than image assets: iOS supplies every emoji glyph.
// The local catalog gives us searchable names/categories and skin-tone variants
// without a private keyboard API or a network request while browsing.
struct PixelEmojiEntry:Decodable,Identifiable{
    let e:String
    let n:String
    let k:String
    let g:Int
    let v:Double
    let s:[String]?
    var id:String{e}
}
private struct PixelEmojiHeadingKey:PreferenceKey{
    static var defaultValue:[Int:CGFloat]{[:]}
    static func reduce(value:inout [Int:CGFloat],nextValue:()->[Int:CGFloat]){
        value.merge(nextValue(),uniquingKeysWith:{_,new in new})
    }
}
enum PixelEmojiCatalog{
    static let entries:[PixelEmojiEntry]={
        guard let asset=NSDataAsset(name:"PixelEmojiCatalog"),
              let rows=try? JSONDecoder().decode([PixelEmojiEntry].self,from:asset.data) else{return []}
        // Do not draw newly introduced characters on iOS releases whose
        // installed Apple Color Emoji font predates the respective version.
        if #available(iOS 18.4,*){return rows}
        if #available(iOS 17.4,*){return rows.filter{$0.v<=15.1}}
        return rows.filter{$0.v<=15}
    }()
    static let categories:[(title:String,icon:String)]=[
        ("SMILEYS E PESSOAS","face.smiling"),("ANIMAIS E NATUREZA","teddybear"),
        ("COMIDAS E BEBIDAS","cup.and.saucer"),("ATIVIDADES","soccerball"),
        ("VIAGENS E LUGARES","car.fill"),("OBJETOS","lightbulb"),
        ("SÍMBOLOS","number"),("BANDEIRAS","flag")
    ]
}

struct PixelEmojiPicker:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixelAccent) private var accent
    var current:String
    // When hosted by the conversation, the parent's existing backdrop and
    // presentation are reused. Other callers keep their independent cover.
    var onClose:(()->Void)?=nil
    let onChoose:(String)->Void
    @State private var search=""
    @State private var category=0
    @State private var expanded=false
    @FocusState private var searchFocused:Bool
    private let columns=Array(repeating:GridItem(.flexible(minimum:28),spacing:2),count:7)

    private var query:String{search.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var results:[PixelEmojiEntry]{
        if query.isEmpty{return PixelEmojiCatalog.entries}
        return PixelEmojiCatalog.entries.filter{
            ($0.n+" "+$0.k+" "+$0.e).range(of:query,options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR")) != nil
        }
    }

    var body:some View{
        if onClose != nil{pickerSurface}
        else{pickerSurface.presentationBackground(.clear)}
    }
    private var pickerSurface:some View{
        GeometryReader{geo in
            let available=max(100,geo.size.height-12)
            let height=min(available,expanded ? max(420,geo.size.height-45):420)
            ZStack(alignment:.bottom){
                if onClose == nil{
                    Color.clear.ignoresSafeArea().contentShape(Rectangle())
                        .onTapGesture{close()}.accessibilityHidden(true)
                }
                panel.frame(height:height)
                    .padding(.bottom,geo.safeAreaInsets.bottom)
                    .frame(maxWidth:.infinity)
                    .background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
                    .accessibilityElement(children:.contain)
                    .accessibilityAction(.escape){close()}
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
                .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
    }

    private var panel:some View{
        VStack(spacing:0){
            Capsule().fill(pixelInk.opacity(0.44)).frame(width:40,height:5)
                .frame(maxWidth:.infinity).padding(.top,10).padding(.bottom,15)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:8).onEnded{value in
                    if value.translation.height < -40{
                        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){expanded=true}
                    }else if value.translation.height > 40 {
                        if expanded{withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){expanded=false}}
                        else{close()}
                    }
                })
                .accessibilityLabel("Ajustar painel de emojis")
                .accessibilityAdjustableAction{direction in
                    if direction == .increment{expanded=true}else if direction == .decrement{expanded=false}
                }
            searchBar.padding(.horizontal,17).padding(.bottom,12)
            ScrollViewReader{reader in
                // One explicit bounded vertical container: the category
                // toolbar is a sibling of the scroll viewport, never a
                // floating child of the reader's implicit layout.
                VStack(spacing:0){
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:12){
                            if results.isEmpty{
                                ContentUnavailableView.search(text:query).padding(.top,24)
                            }else if query.isEmpty{
                                ForEach(PixelEmojiCatalog.categories.indices,id:\.self){g in
                                    VStack(alignment:.leading,spacing:10){
                                        Text(PixelEmojiCatalog.categories[g].title)
                                            .font(.system(size:14)).foregroundStyle(pixelMuted)
                                            .padding(.horizontal,4)
                                            .background{
                                                GeometryReader{geo in
                                                    Color.clear.preference(key:PixelEmojiHeadingKey.self,
                                                        value:[g:geo.frame(in:.named("pixel-emoji-scroll")).minY])
                                                }
                                            }
                                        LazyVGrid(columns:columns,spacing:0){
                                            ForEach(results.filter{$0.g==g}){entry in emojiButton(entry)}
                                        }
                                    }.id(g)
                                }
                            }else{
                                Text("RESULTADOS").font(.system(size:14)).foregroundStyle(pixelMuted)
                                LazyVGrid(columns:columns,spacing:0){ForEach(results){entry in emojiButton(entry)}}
                            }
                        }.padding(.horizontal,12).padding(.bottom,8)
                    }
                    .coordinateSpace(name:"pixel-emoji-scroll")
                    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .clipped()
                    .onPreferenceChange(PixelEmojiHeadingKey.self){positions in
                        if query.isEmpty,let first=positions.filter({$0.value<=28}).max(by:{$0.value<$1.value}){
                            category=first.key
                        }
                    }
                    VStack(spacing:0){
                        Rectangle().fill(pixelInk.opacity(0.10)).frame(height:0.5)
                        HStack(spacing:0){
                            ForEach(PixelEmojiCatalog.categories.indices,id:\.self){g in
                                Button{
                                    searchFocused=false
                                    search=""
                                    category=g
                                    DispatchQueue.main.async{
                                        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){reader.scrollTo(g,anchor:.top)}
                                    }
                                }label:{
                                    Image(systemName:PixelEmojiCatalog.categories[g].icon)
                                        .font(.system(size:18,weight:.medium))
                                        .foregroundStyle(g==category ? pixelInk:pixelMuted)
                                        .frame(width:32,height:32)
                                        .background(g==category ? pixelSurface(0.25):.clear,in:Circle())
                                        .frame(maxWidth:.infinity,minHeight:44)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(PixelEmojiCatalog.categories[g].title)
                                    .accessibilityAddTraits(g==category ? .isSelected:[])
                            }
                        }.padding(.horizontal,22).padding(.top,2).padding(.bottom,4)
                    }
                    .fixedSize(horizontal:false,vertical:true)
                    .background(accountSheetBackground)
                    .zIndex(1)
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .clipped()
        }
    }
    private var searchBar:some View{
        HStack(spacing:10){
            Image(systemName:"magnifyingglass").font(.system(size:20,weight:.medium))
                .foregroundStyle(pixelInk)
            TextField("Pesquisar",text:$search).font(.system(size:17,weight:.medium))
                .foregroundStyle(pixelInk).focused($searchFocused)
                .submitLabel(.search).autocorrectionDisabled()
            if !search.isEmpty{
                Button{search=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}
                    .buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")
            }
        }.padding(.horizontal,13).frame(height:44)
            .pixelGlass(Capsule(),interactive:true)
    }
    @ViewBuilder private func emojiButton(_ entry:PixelEmojiEntry)->some View{
        if let variants=entry.s,!variants.isEmpty{
            baseButton(entry)
                .contextMenu{
                    Button{choose(entry.e)}label:{Text(entry.e)}
                    ForEach(variants,id:\.self){variant in Button{choose(variant)}label:{Text(variant)}}
                }
        }else{baseButton(entry)}
    }
    private func baseButton(_ entry:PixelEmojiEntry)->some View{
        Button{choose(entry.e)}label:{
            Text(entry.e).font(.system(size:30))
                .frame(maxWidth:.infinity,minHeight:50)
                .background(current==entry.e ? accent.opacity(0.14):.clear,in:RoundedRectangle(cornerRadius:11))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(entry.n)
            .accessibilityAddTraits(current==entry.e ? .isSelected:[])
    }
    private func close(){
        searchFocused=false
        if let onClose{onClose()}else{dismiss()}
    }
    private func choose(_ emoji:String){searchFocused=false;onChoose(emoji);close()}
}


/// Over media, use the existing view hierarchy rather than another native
/// sheet: this guarantees there is no opaque system card between the photo
/// and the picker. A clear hit target closes the picker on an outside tap.
struct PixelEmojiInlineOverlay: View {
    let current: String
    let onClose: () -> Void
    let onChoose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keyboardTop: CGFloat?

    var body: some View {
        GeometryReader { geo in
            let keyboardInset = keyboardTop.map { max(0, geo.frame(in: .global).maxY - $0) } ?? 0
            ZStack(alignment: .bottom) {
                Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                PixelEmojiPicker(current: current, onClose: onClose, onChoose: onChoose)
                    .padding(.bottom, keyboardInset)
                    .accessibilityAction(.escape) { onClose() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
                  let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .filter({ $0.activationState == .foregroundActive }).flatMap(\.windows).first(where: { $0.isKeyWindow }) else { return }
            let local = window.convert(frame, from: window.screen.coordinateSpace)
            let overlap = window.bounds.intersection(local)
            let docked = !overlap.isNull && overlap.height >= 100 && overlap.width >= window.bounds.width * 0.8 && local.maxY >= window.bounds.maxY - 3
            let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
            withAnimation(reduceMotion ? nil : .easeInOut(duration: duration)) { keyboardTop = docked ? local.minY : nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { keyboardTop = nil }
        }
    }
}
