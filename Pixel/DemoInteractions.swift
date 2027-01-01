import SwiftUI

// Legacy visual gallery only; native sharing is implemented separately.
struct DemoGallery:View{
    @Environment(\.dismiss) private var dismiss
    let title:String
    let onPick:(Int)->Void
    @State private var albums=false
    var body:some View{VStack(spacing:10){AccountHeader(title:title,left:.close,action:{dismiss()}){EmptyView()};Picker("Galeria",selection:$albums){Text("Fotos").tag(false);Text("Álbuns").tag(true)}.pickerStyle(.segmented).frame(width:160);ScrollView{LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:3),spacing:2){ForEach(0..<24){index in Button{onPick(index);dismiss()}label:{PixelWallpaper(choice:index%8).aspectRatio(1,contentMode:.fit)}}}}.scrollIndicators(.hidden);AccountNote(text:"Galeria fictícia, sem acesso às suas fotos.",centered:true)}.padding(.top,15).background(accountSheetBackground).presentationCornerRadius(38)}
}
