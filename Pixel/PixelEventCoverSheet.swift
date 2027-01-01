import SwiftUI
import PhotosUI
import UIKit

// Compact two-row cover carousel, independently scrollable horizontally.
// The surrounding view scrolls only on unusually short screens.
struct PixelEventCoverSheet:View {
    @Environment(\.dismiss) private var dismiss
    var selected:Int
    var hasPhoto:Bool
    let onChoose:(Int,Data?)->Void

    @State private var picker:PhotosPickerItem?
    @State private var camera=false
    @State private var pendingCapture:Data?
    @State private var loading=false
    @State private var failed=false
    private let options=[-1,0,1,4,2,5,3,6]
    private let names=[0:"Convite",1:"Ligação",2:"Café e conversa",3:"Artes e música",4:"Aniversário",5:"Festa",6:"Futebol"]

    var body:some View {
        VStack(spacing:0){
            AccountHeader(title:"Foto da capa",left:nil,action:{}){
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,16)
            ScrollView {
                VStack(spacing:16){
                    photoActions
                    coverCarousel
                    if loading {
                        ProgressView("Carregando foto…").foregroundStyle(pixelInk)
                    }
                }.padding(.horizontal,16).padding(.bottom,24)
            }.scrollIndicators(.hidden)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background(accountSheetBackground.ignoresSafeArea())
        .presentationCornerRadius(38)
        .fullScreenCover(isPresented:$camera,onDismiss:{
            if let data=pendingCapture{
                pendingCapture=nil
                onChoose(selected,data)
            }
        }){
            PixelCameraCapture{data in pendingCapture=data}
        }
        .onChange(of:picker){_,item in
            guard let item else{return}
            loading=true
            Task{@MainActor in
                defer{loading=false;picker=nil}
                do{
                    guard let bytes=try await item.loadTransferable(type:Data.self),
                          let image=PixelPhotoJPEG.decode(bytes,maxDimension:1200) else{
                        failed=true;return
                    }
                    onChoose(selected,image)
                }catch{failed=true}
            }
        }
        .alert("Não foi possível carregar a foto",isPresented:$failed){Button("OK",role:.cancel){}}
    }

    private var photoActions:some View {
        AccountCard(sheet:true){
            Button{camera=true}label:{photoAction("Tirar foto",icon:"camera")}
                .buttonStyle(.plain).disabled(loading)
            Rectangle().fill(Color.white.opacity(0.12)).frame(height:1/UIScreen.main.scale)
                .padding(.horizontal,20)
            PhotosPicker(selection:$picker,matching:.images){
                photoAction("Escolher foto",icon:"photo")
            }.buttonStyle(.plain).disabled(loading)
        }
    }

    private func photoAction(_ title:String,icon:String)->some View {
        HStack{
            Text(title).font(.system(size:17))
            Spacer()
            Image(systemName:icon).font(.system(size:21,weight:.regular))
                .frame(width:26,height:26).accessibilityHidden(true)
        }.foregroundStyle(pixelInk).padding(.horizontal,20).frame(minHeight:51)
            .contentShape(Rectangle())
    }

    private var coverCarousel:some View {
        let shape=RoundedRectangle(cornerRadius:25,style:.continuous)
        return ScrollView(.horizontal){
            LazyHGrid(rows:[GridItem(.fixed(68),spacing:8),GridItem(.fixed(68),spacing:8)],spacing:8){
                ForEach(options,id:\.self){choice in
                    coverTile(choice)
                }
            }.padding(.horizontal,16).padding(.vertical,12)
        }
        .scrollIndicators(.hidden)
        .frame(height:168)
        .background(Color(white:0.16),in:shape)
        .clipShape(shape)
    }

    private func coverTile(_ choice:Int)->some View {
        let active=selected==choice && !hasPhoto
        return Button{onChoose(choice,nil)}label:{
            ZStack(alignment:.bottom){
                EventCover(index:choice,cornerRadius:14).frame(width:120,height:68)
                    .clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
                if active{
                    RoundedRectangle(cornerRadius:14,style:.continuous)
                        .strokeBorder(.white,lineWidth:2)
                    RoundedRectangle(cornerRadius:12,style:.continuous)
                        .strokeBorder(Color(white:0.16),lineWidth:1.5).padding(3)
                    Image(systemName:"checkmark").font(.system(size:15,weight:.bold))
                        .foregroundStyle(Color(white:0.12))
                        .frame(width:24,height:24).background(.white,in:Circle())
                        .padding(.bottom,5)
                }
            }.frame(width:120,height:68)
        }.buttonStyle(.plain)
            .accessibilityLabel(choice<0 ? "Nenhuma capa":names[choice] ?? "Capa de evento")
            .accessibilityAddTraits(active ? .isSelected:[])
    }
}
