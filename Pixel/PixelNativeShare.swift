import SwiftUI
import Foundation
import Contacts
import CoreTransferable
import UniformTypeIdentifiers

// Only explicitly chosen local app material is prepared for sharing. There is
// no address-book query, automated delivery, network request or invented file.
struct PixelSharedFile:Transferable,Sendable {
    enum Kind:Sendable,Equatable {case contact,text,photo,voice,sticker}
    let name:String
    let data:Data
    let kind:Kind

    static var transferRepresentation:some TransferRepresentation {
        FileRepresentation(exportedContentType:.vCard){(item:PixelSharedFile) in
            try item.transferredFile()
        }.exportingCondition{$0.kind == .contact}
        FileRepresentation(exportedContentType:.plainText){(item:PixelSharedFile) in
            try item.transferredFile()
        }.exportingCondition{$0.kind == .text}
        FileRepresentation(exportedContentType:.jpeg){(item:PixelSharedFile) in
            try item.transferredFile()
        }.exportingCondition{$0.kind == .photo}
        FileRepresentation(exportedContentType:.png){(item:PixelSharedFile) in
            try item.transferredFile()
        }.exportingCondition{$0.kind == .sticker}
        FileRepresentation(exportedContentType:.mpeg4Audio){(item:PixelSharedFile) in
            try item.transferredFile()
        }.exportingCondition{$0.kind == .voice}
    }

    private func transferredFile() throws -> SentTransferredFile {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent("PixelNativeShare",isDirectory:true)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        // Keep files alive for the system activity; remove only old Pixel
        // share copies, not any original photo, recording or system file.
        if let old=try? fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.creationDateKey]){
            for url in old {
                guard let date=(try? url.resourceValues(forKeys:[.creationDateKey]))?.creationDate,
                      Date().timeIntervalSince(date)>86_400 else{continue}
                try? fm.removeItem(at:url)
            }
        }
        let dir=root.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let url=dir.appendingPathComponent(name,isDirectory:false)
        try data.write(to:url,options:[.atomic,.completeFileProtection])
        return SentTransferredFile(url,allowAccessingOriginalFile:false)
    }

    private static func baseName(_ title:String)->String{
        let allowed=CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-_ "))
        let filtered=title.unicodeScalars.map{allowed.contains($0) ? String($0) : "_"}.joined()
        let trimmed=filtered.trimmingCharacters(in:.whitespacesAndNewlines)
        return trimmed.isEmpty ? "Pixel" : String(trimmed.prefix(70))
    }

    static func contact(_ c:Conversation)->PixelSharedFile? {
        guard c.isPerson,!c.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return nil}
        let card=CNMutableContact()
        card.givenName=c.title
        if let phone=c.phone?.trimmingCharacters(in:.whitespacesAndNewlines),!phone.isEmpty {
            card.phoneNumbers=[CNLabeledValue(label:CNLabelPhoneNumberMobile,value:CNPhoneNumber(stringValue:phone))]
        }
        guard let data=try? CNContactVCardSerialization.data(with:[card]),!data.isEmpty else{return nil}
        return .init(name:baseName(c.title)+".vcf",data:data,kind:.contact)
    }

    static func text(_ value:String,title:String)->PixelSharedFile{
        .init(name:baseName(title)+".txt",data:Data(value.utf8),kind:.text)
    }

    static func media(_ message:Message)->PixelSharedFile?{
        let stamp=ISO8601DateFormatter().string(from:message.date)
        let suffix=String(message.id.uuidString.prefix(8))
        if message.kind=="sticker",let data=message.photoJPEG,!data.isEmpty {
            return .init(name:baseName("FIGURINHA-"+stamp+"-"+suffix)+".png",data:data,kind:.sticker)
        }
        if let data=message.recordedAudio,!data.isEmpty{
            return .init(name:baseName("AUDIO-"+stamp+"-"+suffix)+".m4a",data:data,kind:.voice)
        }
        // A video thumbnail is not the original movie.
        if message.videoMedia != nil{return nil}
        if let data=message.photoJPEG,!data.isEmpty{
            return .init(name:baseName("FOTO-"+stamp+"-"+suffix)+".jpg",data:data,kind:.photo)
        }
        return nil
    }

    static func transcript(_ messages:[Message],title:String,contact:String)->PixelSharedFile {
        let lines=messages.map{m in
            let date=m.date.formatted(date:.numeric,time:.shortened)
            let author=m.mine ? "Você" : contact
            return "[\(date)] \(author): \(chatMessageSnippet(m))"
        }
        return text("Pixel — exportação local\n\(title)\n"+lines.joined(separator:"\n"),title:title)
    }

    static func conversation(_ chat:Conversation,photos:Bool,audio:Bool)->[PixelSharedFile]{
        guard chat.groupPreferences?.restricted != true else{return []}
        var files=[transcript(chat.messages,title:"Conversa - "+chat.title,contact:chat.title)]
        let expanded=chat.messages.flatMap{message in
            message.isMediaAlbum ? (message.albumMedia ?? []).map{$0.message(parent:message)}:[message]
        }
        for m in expanded{
            guard let item=media(m) else{continue}
            if (item.kind == .photo && photos) || (item.kind == .voice && audio){files.append(item)}
        }
        return files
    }
}

// SwiftUI delegates presentation, installed activities, recents, editing of
// actions, AirDrop and Files to the OS. No destination is chosen automatically.
struct PixelFileShareButton<Label:View>:View{
    let files:[PixelSharedFile]
    @ViewBuilder var label:()->Label
    var body:some View{
        if files.isEmpty{
            Button(action:{},label:label).disabled(true)
        }else{
            ShareLink(items:files,preview:{SharePreview($0.name)},label:label)
                .buttonStyle(.plain)
        }
    }
}
