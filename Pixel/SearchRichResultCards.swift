import SwiftUI
import Foundation
import UIKit

// Preview metadata is optional so previously saved local messages continue to
// decode. No website or remote document is fetched; files explicitly selected
// by the user are copied only into the local sandbox.
struct PixelLinkMetadata: Codable, Equatable {
    var title:String?=nil
    var summary:String?=nil
    var thumbnailIndex:Int?=nil
    var isVideo:Bool?=nil
}
struct PixelDocumentMetadata: Codable, Equatable {
    var fileName:String
    var bytes:Int?=nil
    var pageCount:Int?=nil
    var typeLabel:String?=nil
    var localID:UUID?=nil
    var localURL:URL? {
        guard let localID, !fileName.isEmpty, fileName != ".", fileName != "..",
              (fileName as NSString).lastPathComponent == fileName else{return nil}
        let url=Self.directory.appendingPathComponent(localID.uuidString,isDirectory:true).appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath:url.path) ? url:nil
    }
    static var directory:URL {FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PixelDocuments",isDirectory:true)}
    static func importLocal(_ url:URL)throws->Self{
        let access=url.startAccessingSecurityScopedResource()
        defer{if access{url.stopAccessingSecurityScopedResource()}}
        let values=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard values.isRegularFile==true,values.isSymbolicLink != true,let bytes=values.fileSize,bytes>=0,bytes<=25_000_000 else{throw CocoaError(.fileReadTooLarge)}
        let id=UUID(),dir=directory.appendingPathComponent(id.uuidString,isDirectory:true)
        let fm=FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let target=dir.appendingPathComponent(url.lastPathComponent)
        do{
            try fm.copyItem(at:url,to:target)
            let size=(try target.resourceValues(forKeys:[.fileSizeKey])).fileSize
            guard size==bytes else{throw CocoaError(.fileReadCorruptFile)}
            try fm.setAttributes([.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication],ofItemAtPath:target.path)
            return .init(fileName:url.lastPathComponent,bytes:bytes,typeLabel:url.pathExtension.uppercased(),localID:id)
        }catch{try? fm.removeItem(at:dir);throw error}
    }
    func removeLocal(){if let localID{try? FileManager.default.removeItem(at:Self.directory.appendingPathComponent(localID.uuidString,isDirectory:true))}}
}

/// Detect only explicit web URLs. Do not interpret bare domains, file paths,
/// custom schemes, or phone numbers as links.
func pixelMessageLinks(_ message:Message)->[URL] {
    guard let pattern=try? NSRegularExpression(pattern:#"https?://[^\s<>"']+"#,options:.caseInsensitive) else{return []}
    let text=message.text
    let range=NSRange(text.startIndex..<text.endIndex,in:text)
    var urls:[URL]=[]
    var seen=Set<String>()
    for match in pattern.matches(in:text,range:range) {
        guard let found=Range(match.range,in:text) else{continue}
        var candidate=String(text[found])
        while let last=candidate.last {
            if ".,!?;:".contains(last) {candidate.removeLast();continue}
            let opening:Character?
            switch last {
            case ")":opening="("
            case "]":opening="["
            case "}":opening="{"
            default:opening=nil
            }
            if let opening,candidate.filter({$0==last}).count>candidate.filter({$0==opening}).count {
                candidate.removeLast();continue
            }
            break
        }
        guard let components=URLComponents(string:candidate),
              let scheme=components.scheme?.lowercased(),scheme=="http" || scheme=="https",
              let host=components.host,!host.isEmpty,
              let url=components.url,
              seen.insert(url.absoluteString).inserted else{continue}
        urls.append(url)
    }
    return urls
}

private func cleanCardText(_ value:String?)->String? {
    guard let clean=value?.trimmingCharacters(in:.whitespacesAndNewlines),!clean.isEmpty else{return nil}
    return clean
}

private func pixelDocumentName(_ message:Message)->String {
    cleanCardText(message.documentMetadata?.fileName) ?? cleanCardText(message.text) ?? "Documento"
}
func pixelDocumentDetails(_ message:Message)->String {
    let metadata=message.documentMetadata
    var pieces:[String]=[]
    if let pages=metadata?.pageCount,pages>0 {pieces.append("\(pages) "+(pages==1 ? "página":"páginas"))}
    if let bytes=metadata?.bytes,bytes>=0 {
        let formatter=ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits=[.useBytes,.useKB,.useMB,.useGB]
        formatter.includesUnit=true
        pieces.append(formatter.string(fromByteCount:Int64(bytes)))
    }
    if let type=cleanCardText(metadata?.typeLabel) {pieces.append(type)}
    else {
        let ext=(pixelDocumentName(message) as NSString).pathExtension.uppercased()
        pieces.append(ext.isEmpty ? "Documento":ext)
    }
    return pieces.joined(separator:", ")
}

struct SearchLinkCard: View {
    let message:Message
    let url:URL
    // The saved message has one metadata record. A second URL in that message
    // keeps its own real URL/domain instead of inheriting an unrelated title.
    private var metadata:PixelLinkMetadata? {
        pixelMessageLinks(message).first==url ? message.linkMetadata:nil
    }
    private var domain:String {url.host ?? url.absoluteString}
    private var title:String {cleanCardText(metadata?.title) ?? url.absoluteString}
    private var summary:String? {cleanCardText(metadata?.summary)}
    var body:some View {
        HStack(alignment:.center,spacing:10) {
            thumbnail
                .frame(width:80,height:80)
                .clipped()
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text(title)
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(pixelInk)
                    .lineLimit(2)
                if let summary{Text(summary)
                    .font(.system(size:12))
                    .foregroundStyle(pixelMuted)
                    .lineLimit(2)}
                Text(domain)
                    .font(.system(size:11))
                    .foregroundStyle(pixelMuted)
                    .lineLimit(1)
            }.frame(maxWidth:.infinity,alignment:.leading)
            .padding(.trailing,11).padding(.vertical,6)
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .frame(minHeight:80)
        .background(pixelAdaptiveColor(dark:0x242625,light:0xECEFEC),in:RoundedRectangle(cornerRadius:26,style:.continuous))
        .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text([title,summary,domain].compactMap{$0}.joined(separator:", ")))
    }
    @ViewBuilder private var thumbnail:some View {
        if let index=metadata?.thumbnailIndex {
            ZStack {
                DemoMediaThumbnail(message:previewMessage(index:index))
                if metadata?.isVideo==true {playBadge}
            }
        }else{
            ZStack{
                Color(white:0.24)
                CompassPreviewIcon()
                    .foregroundStyle(Color(white:0.68))
                    .frame(width:44,height:44)
                if metadata?.isVideo==true {playBadge}
            }
        }
    }
    private var playBadge:some View {
        Image(systemName:"play.fill")
            .font(.system(size:13,weight:.semibold))
            .foregroundStyle(.white)
            .offset(x:1)
            .frame(width:30,height:30)
            .background(.black.opacity(0.55),in:Circle())
    }
    private func previewMessage(index:Int)->Message {
        var copy=message
        copy.kind="image"
        copy.demoMediaIndex=max(0,index)
        return copy
    }
}

private struct CompassPreviewIcon:View {
    var body:some View {
        GeometryReader{geo in
            let w=geo.size.width,h=geo.size.height
            ZStack{
                Circle().fill(.foreground)
                Circle().strokeBorder(Color(white:0.15),lineWidth:0.8).padding(w*0.07)
                Path{p in
                    p.move(to:CGPoint(x:w*0.70,y:h*0.27))
                    p.addLine(to:CGPoint(x:w*0.57,y:h*0.60))
                    p.addLine(to:CGPoint(x:w*0.29,y:h*0.72))
                    p.addLine(to:CGPoint(x:w*0.42,y:h*0.41))
                    p.closeSubpath()
                }.fill(Color(white:0.25))
                Path{p in
                    p.move(to:CGPoint(x:w*0.70,y:h*0.27))
                    p.addLine(to:CGPoint(x:w*0.57,y:h*0.60))
                    p.addLine(to:CGPoint(x:w*0.42,y:h*0.41))
                    p.closeSubpath()
                }.fill(Color(white:0.42))
            }
        }
    }
}

struct SearchDocumentCard: View {
    let message:Message
    var body:some View {
        HStack(spacing:16) {
            documentThumbnail
                .frame(width:37,height:48)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:5) {
                Text(pixelDocumentName(message))
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(pixelInk)
                    .lineLimit(2)
                Text(pixelDocumentDetails(message))
                    .font(.system(size:11))
                    .foregroundStyle(pixelMuted)
                    .lineLimit(1)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,13).padding(.vertical,8)
        .frame(minHeight:65)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background(pixelAdaptiveColor(dark:0x242625,light:0xECEFEC),in:RoundedRectangle(cornerRadius:26,style:.continuous))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text("\(pixelDocumentName(message)), \(pixelDocumentDetails(message))"))
    }
    private var documentThumbnail:some View {
        RoundedRectangle(cornerRadius:11,style:.continuous)
            .fill(LinearGradient(colors:[Color(white:0.58),Color(white:0.27)],startPoint:.top,endPoint:.bottom))
            .overlay{RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(.white.opacity(0.18),lineWidth:0.8)}
    }
}

// The conversation file card follows the message's own theme, unlike the
// neutral search-result card. It describes only the saved document metadata.
func pixelDocumentCaption(_ message:Message)->String? {
    guard message.documentMetadata != nil else{return nil}
    let caption=message.text.trimmingCharacters(in:.whitespacesAndNewlines)
    guard !caption.isEmpty, !["Prévia de documento (somente metadados)", "Document preview (metadata only)"].contains(caption) else{return nil}
    return caption
}

func pixelChatDocumentSize(_ bytes:Int?)->String {
    guard let bytes,bytes>=0 else{return "Tamanho não informado"}
    if bytes<10{return "\(bytes) B"}
    let units=["KB","MB","GB","TB"]
    var value=Double(bytes)/1000
    var unit=0
    while value>=1000,unit<units.count-1{value/=1000;unit+=1}
    let f=NumberFormatter()
    f.locale=Locale(identifier:"pt_BR")
    f.numberStyle = .decimal
    f.usesGroupingSeparator=false
    f.minimumFractionDigits=value<1 ? 2:0
    f.maximumFractionDigits=2
    return (f.string(from:NSNumber(value:value)) ?? "—")+" "+units[unit]
}

private struct PixelChatFileGlyph:View {
    let extensionLabel:String
    let scale:CGFloat
    var body:some View{
        ZStack(alignment:.bottom){
            Canvas{context,size in
                let w=size.width,h=size.height
                func pt(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x*w,y:y*h)}
                var body=Path()
                body.move(to:pt(0.16,0.01))
                body.addLine(to:pt(0.63,0.01))
                body.addLine(to:pt(0.98,0.29))
                body.addLine(to:pt(0.98,0.84))
                body.addQuadCurve(to:pt(0.84,0.99),control:pt(0.98,0.99))
                body.addLine(to:pt(0.16,0.99))
                body.addQuadCurve(to:pt(0.02,0.84),control:pt(0.02,0.99))
                body.addLine(to:pt(0.02,0.16))
                body.addQuadCurve(to:pt(0.16,0.01),control:pt(0.02,0.01))
                body.closeSubpath()
                context.fill(body,with:.color(Color(red:0.43,green:0.50,blue:0.53)))
                var fold=Path()
                fold.move(to:pt(0.63,0.01));fold.addLine(to:pt(0.98,0.29))
                fold.addLine(to:pt(0.69,0.29));fold.addQuadCurve(to:pt(0.63,0.23),control:pt(0.63,0.29))
                fold.closeSubpath()
                context.fill(fold,with:.color(Color(red:0.67,green:0.72,blue:0.75)))
            }
            Text(extensionLabel).font(.system(size:6.6*scale,weight:.semibold))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
                .padding(.horizontal,1.5*scale).padding(.bottom,5*scale)
        }.frame(width:21*scale,height:26*scale)
            .accessibilityHidden(true)
    }
}

struct PixelChatDocumentCard:View {
    let message:Message
    let width:CGFloat
    let ink:Color
    let secondary:Color
    let fill:Color
    var scale:CGFloat=1
    private var name:String{pixelDocumentName(message)}
    private var extensionLabel:String{
        let ext=(name as NSString).pathExtension.uppercased()
        return ext.isEmpty ? "DOC":String(ext.prefix(3))
    }
    private var sizeLabel:String{pixelChatDocumentSize(message.documentMetadata?.bytes)}
    var body:some View{
        HStack(spacing:8*scale){
            PixelChatFileGlyph(extensionLabel:extensionLabel,scale:scale)
            VStack(alignment:.leading,spacing:3*scale){
                Text(name).font(.system(size:17*scale,weight:.regular))
                    .foregroundStyle(ink).lineLimit(2).truncationMode(.middle)
                Text(sizeLabel).font(.system(size:12*scale))
                    .foregroundStyle(secondary).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,13*scale).padding(.vertical,9*scale)
        .frame(minHeight:58*scale)
        .frame(width:max(1,width),alignment:.leading)
        .background(fill,in:RoundedRectangle(cornerRadius:17*scale,style:.continuous))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text("\(name), \(sizeLabel)"))
    }
}

// Size the bubble to the filename/size, rather than a fixed card stretched
// by the invisible metadata placeholder. Real user captions remain visible.
struct PixelChatDocumentContent<Stamp:View>:View {
    let message:Message
    let maximumWidth:CGFloat
    let ink:Color
    let secondary:Color
    let fill:Color
    var scale:CGFloat=1
    var captionFont:CGFloat=16
    @ViewBuilder var stamp:()->Stamp
    private var width:CGFloat{
        let name=pixelDocumentName(message) as NSString
        let size=pixelChatDocumentSize(message.documentMetadata?.bytes) as NSString
        let nameWidth=name.size(withAttributes:[.font:UIFont.systemFont(ofSize:17*scale)]).width
        let sizeWidth=size.size(withAttributes:[.font:UIFont.systemFont(ofSize:12*scale)]).width
        // 21pt file glyph, 8pt gap, and two 13pt horizontal insets.
        let natural=ceil(max(nameWidth,sizeWidth)+55*scale)
        return min(max(1,maximumWidth),max(137*scale,natural))
    }
    var body:some View{
        VStack(alignment:.trailing,spacing:5*scale){
            PixelChatDocumentCard(message:message,width:width,
                ink:ink,secondary:secondary,fill:fill,scale:scale)
            if let caption=pixelDocumentCaption(message){
                VStack(alignment:.leading,spacing:5*scale){
                    Text(caption).font(.system(size:captionFont))
                        .foregroundStyle(ink).fixedSize(horizontal:false,vertical:true)
                    if let translated=message.translatedText,!translated.isEmpty,translated != caption{
                        Rectangle().fill(secondary.opacity(0.45)).frame(height:0.7*scale)
                        Text(translated).font(.system(size:captionFont)).foregroundStyle(ink)
                            .fixedSize(horizontal:false,vertical:true)
                        Text("Traduzida"+(message.translationLanguage.map{" · "+$0} ?? ""))
                            .font(.system(size:11*scale)).foregroundStyle(secondary)
                    }
                }.frame(width:max(1,width-12*scale),alignment:.leading).padding(.horizontal,6*scale)
            }
            stamp().padding(.trailing,7*scale).padding(.bottom,2*scale)
        }.frame(width:width,alignment:.trailing)
    }
}
