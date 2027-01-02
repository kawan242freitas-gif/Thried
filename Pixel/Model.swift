import SwiftUI
import Foundation
import UIKit

struct Message: Identifiable, Codable, Equatable {
    var id = UUID(); var text: String; var mine: Bool; var date = Date(); var kind: String? = nil; var duration: Int? = nil; var transcript: String? = nil; var starred: Bool? = nil; var replyToID: UUID? = nil; var quotedText: String? = nil; var quotedMine: Bool? = nil; var reaction: String? = nil
    var demoMediaIndex:Int?=nil;var demoLivePhoto:Bool?=nil
    var linkMetadata:PixelLinkMetadata?=nil
    var documentMetadata:PixelDocumentMetadata?=nil
    var sharedContacts:[PixelSharedContactCard]?=nil
    var pollMetadata:PixelPollMetadata?=nil
    var eventMetadata:PixelSearchEventMetadata?=nil
    var photoJPEG:Data?=nil
    var recordedAudio:Data?=nil
    var videoMedia:PixelVideoMedia?=nil
    var videoNote:Bool?=nil
    var albumMedia:[PixelAlbumMedia]?=nil
    var livePhotoMotion:PixelVideoMedia?=nil
    var allVideoMedia:[PixelVideoMedia]{
        (videoMedia.map{[$0]} ?? [])+(livePhotoMotion.map{[$0]} ?? [])+(albumMedia ?? []).flatMap(\.allVideoMedia)
    }
    var isMediaAlbum:Bool{kind=="album" && (albumMedia?.count ?? 0)>=2}
    var isLivePhoto:Bool{livePhotoMotion != nil || demoLivePhoto==true}
    var locationLatitude:Double?=nil
    var locationLongitude:Double?=nil
    var locationPreviewJPEG:Data?=nil
    var locationAccuracy:Double?=nil
    var locationRequestMetadata:PixelLocationRequestMetadata?=nil
    var liveLocationMetadata:PixelLiveLocationMetadata?=nil
    var translatedText:String?=nil
    var translationLanguage:String?=nil
    var reportedAt:Date?=nil
    var stickerID:UUID?=nil
}
/// Local request record only; it never reads the recipient's position.
struct PixelLocationRequestMetadata:Codable,Equatable{
    var recipientName:String
    var cancelledAt:Date?=nil
    var isCancelled:Bool{cancelledAt != nil}
}
enum PixelLiveLocationDuration:Int,Codable,CaseIterable,Identifiable{
    case fifteenMinutes=900,oneHour=3600,eightHours=28800
    var id:Int{rawValue}
    var title:String{
        switch self{case .fifteenMinutes:return "15 minutos";case .oneHour:return "1 hora";case .eightHours:return "8 horas"}
    }
}
/// A UI simulation with a deadline; never starts a CLLocationManager or
/// shares coordinates with another device.
struct PixelLiveLocationMetadata:Codable,Equatable{
    var duration:PixelLiveLocationDuration
    var startedAt:Date
    var stoppedAt:Date?=nil
    var endsAt:Date{startedAt.addingTimeInterval(TimeInterval(duration.rawValue))}
    func isActive(at date:Date=Date())->Bool{stoppedAt==nil && date<endsAt}
}
enum PixelPollCloseDuration:Int,CaseIterable,Identifiable {
    case fiveMinutes=300,fifteenMinutes=900,thirtyMinutes=1800
    case oneHour=3600,fiveHours=18000,twentyFourHours=86400
    var id:Int{rawValue}
    var title:String{
        switch self{
        case .fiveMinutes:return "5 minutos"
        case .fifteenMinutes:return "15 minutos"
        case .thirtyMinutes:return "30 minutos"
        case .oneHour:return "1 hora"
        case .fiveHours:return "5 horas"
        case .twentyFourHours:return "24 horas"
        }
    }
    func deadline(from now:Date=Date())->Date{now.addingTimeInterval(TimeInterval(rawValue))}
}
struct PixelPollMetadata:Codable,Equatable {
    static let maximumOptions=10
    static func validCreation(question:String,options:[String])->Bool{
        let normalized=options.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
        return !question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
            (2...maximumOptions).contains(normalized.count) &&
            normalized.allSatisfy{!$0.isEmpty} &&
            Set(normalized.map{$0.lowercased()}).count==normalized.count
    }
    var question:String
    var options:[String]
    var multiple:Bool?=nil
    // Stored as an absolute deadline, so reopening the app cannot restart it.
    // Older polls decode nil and stay open.
    var closesAt:Date?=nil
    var localVotes:[Int]?=nil
    func isClosed(at now:Date=Date())->Bool{closesAt.map{now >= $0} ?? false}
    // Optional for old conversations: never invent a date for an existing vote.
    var localVoteDates:[Int:Date]?=nil

    var selectedOptions:Set<Int>{
        let valid=(localVotes ?? []).filter{options.indices.contains($0)}
        if multiple==false{return Set(valid.prefix(1))}
        return Set(valid)
    }
    var hasVotes:Bool{!selectedOptions.isEmpty}
    func voteCount(for option:Int)->Int{selectedOptions.contains(option) ? 1:0}
    func voteDate(for option:Int)->Date?{
        guard selectedOptions.contains(option) else{return nil}
        return localVoteDates?[option]
    }
    func isLeading(_ option:Int)->Bool{voteCount(for:option)>0}

    mutating func toggleVote(_ option:Int,now:Date=Date()){
        guard !isClosed(at:now),options.indices.contains(option) else{return}
        var votes=selectedOptions
        var dates=(localVoteDates ?? [:]).filter{votes.contains($0.key)}
        if votes.contains(option){
            votes.remove(option);dates.removeValue(forKey:option)
        }else if multiple==false{
            votes=[option];dates=[option:now]
        }else{
            votes.insert(option);dates[option]=now
        }
        localVotes=votes.sorted()
        localVoteDates=dates
    }
}
struct PixelSearchEventMetadata:Codable,Equatable {
    var title:String
    var start:Date
    var location:String?=nil
}
struct Conversation: Identifiable, Codable, Equatable {
    var id = UUID(); var title: String; var initials: String; var color: Int
    var unread: Int = 0; var favorite = false; var archived = false; var muted:Bool? = nil; var group = false; var phone: String? = nil; var username: String? = nil; var birthday: Date? = nil
    var messages: [Message];var groupPreferences:DemoGroupPreferences?=nil;var locked:Bool?=nil;var blocked:Bool?=nil
    var birthdayYearKnown:Bool?=nil
    var qrProfileID:UUID?=nil
    // Separate from group metadata and backwards-compatible with old records.
    var contactSavePhotosPreference:String?=nil
    var contactRecado:PixelChatRecado?=nil
    var savePhotosPreference:String{
        let value=(group ? groupPreferences?.savePhotos:contactSavePhotosPreference) ?? "Padrão"
        return ["Padrão","Sempre","Nunca"].contains(value) ? value:"Padrão"
    }
    var broadcastRecipientIDs:[UUID]?=nil
    var isBroadcast:Bool{broadcastRecipientIDs != nil}
    var isPerson:Bool{!group && !isBroadcast}
    var manuallyUnread: Bool? = nil
    var pinned: Bool? = nil
    var pinnedAt: Date? = nil
    var pinnedMessageID:UUID?=nil
    // Retained only for backwards-compatible decoding of old group records.
    var communityID: UUID? = nil
    var lastActivityAt: Date? = nil
    // Optional for backwards-compatible decoding of previously saved conversations.
    var unknownSender:Bool? = nil
    var trustedSender:Bool? = nil
    var reportedAt:Date? = nil
    var demoCountry:String? = nil
    var isUnknownSender:Bool{isPerson && unknownSender==true}
    var shouldShowSafetyReview:Bool{isUnknownSender && trustedSender != true && blocked != true && !messages.contains(where:{$0.mine})}
    var permitsOutgoingReadReceipt:Bool{!isUnknownSender || messages.contains(where:{$0.mine})}
    var isPinned: Bool { pinned ?? title.hasPrefix("Minhas notas") }
}
func pixelProfileInitials(_ name:String)->String {
    let value=name.split(separator:" ").prefix(2).map{String($0.prefix(1))}.joined().uppercased()
    return value.isEmpty ? "P":value
}
struct PixelProfile: Codable { var name = "Meu perfil"; var handle = "pixel"; var bio = "Disponível";var photoJPEG:Data?=nil;var phone:String?=nil;var links:[String]?=nil;var usernameAudience:String?=nil }
@MainActor final class PixelStore: ObservableObject {
    @Published var chatScreenVisible=false
    var activeChatID:UUID?=nil
    @Published private(set) var statusInbox=PixelStatusInbox()
    @Published private(set) var ownStatuses:[UpdateStory]=[]
    private var nextOwnStatusID = -1
    var nextStatusExpiry:Date?{(ownStatuses + statusInbox.stories).compactMap(\.expiresAt).min()}
    var unreadMessageCount:Int { unreadMessageCount(excluding:nil) }
    var unreadConversationCount:Int {
        conversations.filter{ !$0.archived && $0.locked != true && $0.unread>0 }.count
    }
    func unreadMessageCount(excluding id:UUID?)->Int {
        conversations.filter{ $0.id != id && !$0.archived && $0.locked != true && $0.manuallyUnread != true }
            .reduce(0){$0+max(0,$1.unread)}
    }
    func markStatusViewed(_ id:Int,segment:Int){
        guard statusInbox.markViewed(id,segment:segment) else{return}
        saveStatusInbox()
    }
    func isIncomingStatusLiked(_ id:Int,segment:Int)->Bool{
        statusInbox.liked?[id]?.contains(segment)==true
    }
    func toggleIncomingStatusLike(_ id:Int,segment:Int){
        guard let story=statusInbox.stories.first(where:{$0.id==id && $0.isActive()}),(0..<max(1,story.frames)).contains(segment) else{return}
        var liked=statusInbox.liked ?? [:]
        if liked[id]?.contains(segment)==true{liked[id]?.remove(segment)}
        else{liked[id,default:[]].insert(segment)}
        statusInbox.liked=liked
        saveStatusInbox()
    }
    func hideIncomingStatus(_ id:Int){statusInbox.stories.removeAll{$0.id==id};statusInbox.viewed.removeValue(forKey:id);statusInbox.liked?.removeValue(forKey:id);saveStatusInbox()}
    func simulateIncomingStatus(){
        pruneIncomingStatuses()
        // The local simulation uses a known demo conversation when available,
        // allowing the same status to be reflected in all three avatar surfaces.
        let eligible=conversations.filter{
            $0.isPerson && !$0.isUnknownSender && !$0.title.hasPrefix("Minhas notas") &&
            $0.blocked != true && $0.locked != true && !$0.archived
        }
        let target=eligible.first{statusInbox.activeStories(for:$0.id).isEmpty} ?? eligible.first
        statusInbox.addDemo(contact:target);saveStatusInbox()
    }
    func contactStatusRing(for id:UUID,now:Date=Date())->PixelContactStatusRingState{
        guard let contact=chat(id),contact.isPerson,!contact.isUnknownSender,
              contact.blocked != true else{return .none}
        if contact.title.hasPrefix("Minhas notas"){
            return ownStatuses.contains(where:{$0.isActive(at:now)}) ? .unseen:.none
        }
        let active=statusInbox.activeStories(for:id,now:now)
        guard !active.isEmpty else{return .none}
        let unseen=active.contains{story in
            let viewed=statusInbox.viewed[story.id]?.filter{(0..<max(0,story.frames)).contains($0)}.count ?? 0
            return viewed<max(1,story.frames)
        }
        return unseen ? .unseen:.seen
    }
    func pruneIncomingStatuses(){
        var updated=statusInbox
        if updated.pruneExpired(){statusInbox=updated;saveStatusInbox()}
    }
    func pruneStatuses(){
        pruneIncomingStatuses()
        let now=Date()
        let expired=ownStatuses.filter{!$0.isActive(at:now)}
        guard !expired.isEmpty else{return}
        ownStatuses.removeAll{!$0.isActive(at:now)}
        saveOwnStatuses()
        for story in expired{removeUnreferencedStatusMovie(story.videoMedia)}
    }
    func publishOwnStatus(_ input:UpdateStory){
        pruneStatuses()
        var story=input
        story.id=nextOwnStatusID
        nextOwnStatusID-=1
        story.name="Meu status";story.createdAt=Date();story.archived=false;story.channel=false;story.contactID=nil
        ownStatuses.append(story)
        saveOwnStatuses()
    }
    func removeOwnStatus(_ id:Int){
        guard let story=ownStatuses.first(where:{$0.id==id}) else{return}
        ownStatuses.removeAll{$0.id==id}
        saveOwnStatuses()
        removeUnreferencedStatusMovie(story.videoMedia)
    }
    private func saveOwnStatuses(){
        if let data=try? JSONEncoder().encode(ownStatuses){
            defaults.set(data,forKey:"pixel.status.own.v2")
            defaults.set(nextOwnStatusID,forKey:"pixel.status.own.nextID")
            defaults.removeObject(forKey:"pixel.status.own.local")
        }
    }
    private func restoreOwnStatuses(){
        if let data=defaults.data(forKey:"pixel.status.own.v2"),
           let saved=try? JSONDecoder().decode([UpdateStory].self,from:data){ownStatuses=saved.filter(\.isOwn)}
        else if let legacy=defaults.data(forKey:"pixel.status.own.local"),let story=try? JSONDecoder().decode(UpdateStory.self,from:legacy),story.isOwn{
            ownStatuses=[story]
        }
        ownStatuses.sort{($0.createdAt ?? .distantPast)<($1.createdAt ?? .distantPast)}
        nextOwnStatusID=min(-1,defaults.integer(forKey:"pixel.status.own.nextID"),(ownStatuses.map(\.id).min() ?? 0)-1)
        saveOwnStatuses()
        pruneStatuses()
    }
    private func removeUnreferencedStatusMovie(_ movie:PixelVideoMedia?){
        guard let movie,
              !ownStatuses.contains(where:{$0.videoMedia?.id==movie.id}),
              !conversations.contains(where:{$0.messages.contains(where:{$0.allVideoMedia.contains(where:{$0.id==movie.id})})}) else{return}
        PixelVideoFiles.removeDraft(movie)
    }
    private func saveStatusInbox(){
        if let data=try? JSONEncoder().encode(statusInbox){defaults.set(data,forKey:"pixel.status.inbox.v1")}
    }
    @Published var chatTabReturnTransition=false
    @Published var archiveSelectionVisible=false
    @Published private(set) var mediaTabBarOwners:Set<UUID>=[]
    @Published var lockNotice=false
    @Published var lockAuthFailed=false
    @Published var lockHelp=false
    var mediaTabBarHidden:Bool{!mediaTabBarOwners.isEmpty}
    var conversationTabBarHidden: Bool { (chatScreenVisible && !chatTabReturnTransition) || archiveSelectionVisible || mediaTabBarHidden }
    func setMediaScreenVisible(_ token:UUID,_ visible:Bool){
        if visible{mediaTabBarOwners.insert(token)}else{mediaTabBarOwners.remove(token)}
    }
    private(set) var historyRevision=UUID()
    @Published private(set) var conversations: [Conversation] = [] {didSet{historyRevision=UUID()}}
    @Published var profile = PixelProfile() { didSet { saveProfile() } }
    @Published var chatLists: [PixelChatList] = PixelChatList.defaults { didSet { if let data = try? JSONEncoder().encode(chatLists) { defaults.set(data, forKey: "pixel.lists.v1") } } }
    var availableStandardLists:[PixelChatList] { PixelChatList.defaults.filter { d in !chatLists.contains(where: {$0.id == d.id}) } }
    func updateListMembers(_ id:String,members:Set<UUID>){if let i=chatLists.firstIndex(where:{$0.id==id}){chatLists[i].members=Array(members)}}
    private let defaults: UserDefaults
    private var historyDatabase:PixelChatDatabase?
    private var committedHistory:[Conversation]=[]
    @Published var historyStorageError=false
    init(defaults: UserDefaults = .standard, historyURL:URL?=nil) {
        self.defaults = defaults
        if let data=defaults.data(forKey:"pixel.status.inbox.v1"),let saved=try? JSONDecoder().decode(PixelStatusInbox.self,from:data){statusInbox=saved}
        pruneIncomingStatuses()
        if let data=defaults.data(forKey:"pixel.lists.v1"),let saved=try? JSONDecoder().decode([PixelChatList].self,from:data){chatLists=saved.filter { !($0.standard && $0.id == "communities") }}
        restoreHistory(at:historyURL)
        restoreOwnStatuses()
        if let data = defaults.data(forKey: "pixel.profile.v1"), let saved = try? JSONDecoder().decode(PixelProfile.self, from: data) { profile = saved }
        guard historyDatabase != nil else{return}
        // Migrate the former settings-only broadcast lists once. Never deliver
        // messages or duplicate lists on a subsequent launch.
        if !defaults.bool(forKey:"pixel.broadcast.migrated.v2"){
            if let data=defaults.data(forKey:"pixel.broadcast.local"),let old=try? JSONDecoder().decode([[UUID]].self,from:data){
                for (index,ids) in old.enumerated(){
                    let valid=validBroadcastRecipients(Set(ids))
                    // Preserve even an old empty list; its recipients can be repaired.
                    let item=Conversation(title:"Lista de transmissão \(index+1)",initials:"T",color:2,messages:[],broadcastRecipientIDs:valid,lastActivityAt:Date())
                    conversations.insert(item,at:0)
                }
                guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.broadcast.migrated.v2")
        }
        // Migration adds one reserved fictional sender, without overwriting chats.
        // Fill the pre-existing fictional creative group's member metadata once,
        // only when it still matches the original untouched sample.
        if !defaults.bool(forKey:"pixel.demo.groupMembers.v1"){
            if let i=conversations.firstIndex(where:{$0.group && $0.title=="Estúdio criativo" && $0.groupPreferences==nil && $0.messages.contains(where:{$0.text=="Maya: Temos novidades para o projeto."})}){
                let members=conversations.filter{["Luna Ribeiro","Theo Alves","Maya Costa","Rafa Mendes"].contains($0.title) && !$0.group}.map(\.id)
                var p=DemoGroupPreferences();p.members=members;p.membersKnown=true
                conversations[i].groupPreferences=p;guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.demo.groupMembers.v1")
        }
        if !defaults.bool(forKey:"pixel.demo.unknown.v1"){
            if !conversations.contains(where:{$0.id==Self.unknownDemoID}){
                conversations.insert(Conversation(id:Self.unknownDemoID,title:"+1 (202) 555-0148",initials:"?",color:2,unread:1,phone:"+1 (202) 555-0148",messages:[Message(text:"Olá! Você está disponível para conversar?",mine:false)],lastActivityAt:Date(),unknownSender:true,demoCountry:"Estados Unidos"),at:0)
                guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.demo.unknown.v1")
        }
        if !defaults.bool(forKey:"pixel.demo.photoAlbum.v1"){
            if !conversations.contains(where:{$0.id==Self.photoAlbumDemoID}){
                let now=Date()
                let recent=(0..<15).reversed().map{i in
                    Message(text:"",mine:i<8,date:now.addingTimeInterval(-Double(i+1)*300),kind:"photo",demoMediaIndex:i,demoLivePhoto:i<7)
                }
                let prior=(15..<18).reversed().map{i in
                    Message(text:"Estudo de composição",mine:true,date:(Calendar.current.date(byAdding:.month,value:-1,to:now) ?? now).addingTimeInterval(-Double(i)*120),kind:"photo",demoMediaIndex:i)
                }
                conversations.append(Conversation(id:Self.photoAlbumDemoID,title:"Álbum de demonstração",initials:"AD",color:3,group:true,messages:prior+recent))
                guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.demo.photoAlbum.v1")
        }
        if !defaults.bool(forKey:"pixel.demo.gifCollection.v1"){
            if !conversations.contains(where:{$0.id==Self.gifCollectionDemoID}){
                let now=Date()
                let clips=(0..<7).reversed().map{i in
                    Message(text:"",mine:i<4,date:now.addingTimeInterval(-Double(i+1)*180),kind:"gif",demoMediaIndex:i)
                }
                conversations.append(Conversation(id:Self.gifCollectionDemoID,title:"Clipes de demonstração",initials:"CD",color:1,group:true,messages:clips))
                guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.demo.gifCollection.v1")
        }
        if !defaults.bool(forKey:"pixel.demo.richSearch.v1"){
            if !conversations.contains(where:{$0.id==Self.richSearchDemoID}){
                let now=Date();let cal=Calendar.current
                func date(_ month:Int,_ minutes:Double)->Date{
                    (cal.date(byAdding:.month,value:month,to:now) ?? now).addingTimeInterval(-minutes*60)
                }
                var samples:[Message]=[]
                // Explicitly reserved example domains, no fetched previews and no
                // addresses, titles, contacts or personal files from the reference.
                let links:[(String,String?,String?,Int?,Bool,Int)]=[
                    ("https://video.example.com/estudo",nil,nil,0,true,0),
                    ("https://example.org/projetos/revisao",nil,nil,nil,false,0),
                    ("https://example.net/design", "Inspiração para o projeto","Coleção ilustrativa de ideias de interface.",2,false,0),
                    ("https://video.example.com/animacao","Estudo de animação",nil,5,true,-1),
                    ("https://example.com/documentacao","Documentação demonstrativa","Exemplo local, sem consulta ao site.",nil,false,-2),
                    ("https://example.org/colecoes","Coleções criativas",nil,3,false,-2)
                ]
                for (i,l) in links.enumerated(){samples.append(Message(text:i==1 ? "Veja estas referências para o próximo projeto: "+l.0:l.0,mine:i%2==0,date:date(l.5,Double(i+1)*180),kind:"link",linkMetadata:PixelLinkMetadata(title:l.1,summary:l.2,thumbnailIndex:l.3,isVideo:l.4)))}
                let documents:[(String,Int,Int?,String,Int)]=[
                    ("Estudo-de-animacao.mov",225_300_000,nil,"Filme do QuickTime",0),
                    ("Projeto-Pixel.pdf",525_000,7,"Documento PDF",0),
                    ("Composicao.heic",1_100_000,nil,"Imagem HEIF",0),
                    ("Guia-de-interface.pdf",274_000,3,"Documento PDF",-1),
                    ("Referencias.pdf",835_000,5,"Documento PDF",-2),
                    ("Especificacao.pdf",613_000,10,"Documento PDF",-2)
                ]
                for (i,d) in documents.enumerated(){samples.append(Message(text:"",mine:i%3 != 2,date:date(d.4,Double(i+1)*210),kind:"document",documentMetadata:PixelDocumentMetadata(fileName:d.0,bytes:d.1,pageCount:d.2,typeLabel:d.3)))}
                let durations=[24,63,41,78,36,95,12,9,16,14,21,13,37,52,18]
                for (i,duration) in durations.enumerated(){samples.append(Message(text:"",mine:i<8,date:date(i<13 ? 0:-1,Double(i+1)*25),kind:"video",duration:duration,demoMediaIndex:i+20))}
                let voiceDurations=[3,6,5,5,9,17,30,8,69,8]
                for (i,duration) in voiceDurations.enumerated(){samples.append(Message(text:"",mine:i%2==1,date:date(i<5 ? 0:-1,Double(i+1)*19),kind:"voice",duration:duration))}
                samples.append(Message(text:"Qual visual vamos testar primeiro?",mine:true,date:date(0,120),kind:"poll",pollMetadata:PixelPollMetadata(question:"Qual visual vamos testar primeiro?",options:["Tema escuro","Tema azul","Tema claro"])))
                samples.sort{$0.date<$1.date}
                conversations.append(Conversation(id:Self.richSearchDemoID,title:"Laboratório Pixel",initials:"LP",color:2,group:true,messages:samples))
                guard save() else{return}
            }
            defaults.set(true,forKey:"pixel.demo.richSearch.v1")
        }
        if let data=defaults.data(forKey:"pixel.privacy.blocked"),let old=try? JSONDecoder().decode([UUID].self,from:data){
            for id in old { setBlocked(id,true) }
            defaults.removeObject(forKey:"pixel.privacy.blocked")
        }
    }
    // Reserved identity for the fictional payment merchant. Viewing its
    // information never creates a chat or accesses the iPhone's contacts.
    static let paymentMerchantDemoID=UUID(uuidString:"FF59136E-177A-4D73-971D-EF4A23B8845A")!
    func openPaymentMerchantDemo()->UUID {
        let id=Self.paymentMerchantDemoID
        if chat(id)==nil {
            conversations.insert(Conversation(id:id,title:"Loja Exemplo",initials:"LE",color:0,messages:[],lastActivityAt:Date()),at:0)
            save()
        }
        return id
    }
    static let richSearchDemoID=UUID(uuidString:"F1C86729-40CC-4FBC-83B8-76756A4B9570")!
    static let gifCollectionDemoID=UUID(uuidString:"028E4672-CF79-411A-A58D-9C151D74023B")!
    static let photoAlbumDemoID=UUID(uuidString:"6811AC51-68B4-4F43-850F-2997938C9F3F")!
    static let unknownDemoID=UUID(uuidString:"FF5C2041-6D80-4F7A-8E6E-8765FA17D048")!
    static let demo: [Conversation] = [
        .init(title: "Minhas notas (Você)", initials: "P", color: 0, favorite: true, messages: [.init(text: "Ideias para o Pixel", mine: true, date: Calendar.current.date(byAdding:.day,value:-9,to:Date()) ?? Date(),kind:"voice",duration:15)]),
        .init(title: "Luna Ribeiro", initials: "LR", color: 1, unread: 2, messages: [.init(text: "Oi! Já viu a nova interface?", mine: false),.init(text: "Ficou muito boa!", mine: false)]),
        .init(title: "Theo Alves", initials: "TA", color: 2, messages: [.init(text: "Vamos testar mais tarde?", mine: false),.init(text:"",mine:false,kind:"voice",duration:4),.init(text:"Combinado!",mine:true),.init(text:"",mine:false,kind:"voice",duration:10,transcript:"Te encontro mais tarde para conversarmos sobre as novidades."),.init(text:"Oi",mine:false),.init(text:"Oi",mine:true)]),
        .init(title: "Estúdio criativo", initials: "EC", color: 3, unread: 3, group: true, messages: [.init(text: "Maya: Temos novidades para o projeto.", mine: false)]),
        .init(title: "Maya Costa", initials: "MC", color: 4, messages: [.init(text: "Pode ser às 18h?", mine: false)]),
        .init(title: "Rafa Mendes", initials: "RM", color: 0, archived: true, messages: [.init(text: "Até logo!", mine: false)]),
        .init(title:"Lia Monteiro",initials:"LM",color:2,messages:[.init(text:"Pode deixar!",mine:true)]),
        .init(title:"Casa & família",initials:"CF",color:3,group:true,messages:[.init(text:"Combinado para amanhã.",mine:false)]),
        .init(title:"Nina Campos",initials:"NC",color:1,messages:[.init(text:"Obrigada!",mine:false)]),
        .init(title:"Clube criativo",initials:"CC",color:4,group:true,messages:[.init(text:"Já podemos começar.",mine:false)]),
        .init(title:"Central de entregas",initials:"CE",color:0,messages:[.init(text:"Ligação de voz",mine:true,kind:"call")]),
        .init(title:"Isabela Martins",initials:"IM",color:3,messages:[.init(text:"Figurinha",mine:false,date:Date().addingTimeInterval(-86400),kind:"sticker")]),
        .init(title:"Loja de demonstração",initials:"LD",color:1,messages:[.init(text:"Seu pedido fictício está pronto.",mine:false,date:Date().addingTimeInterval(-518400))]),
        .init(title:"Atendimento Pixel",initials:"AP",color:2,messages:[.init(text:"Mensagem de demonstração, nenhuma conta foi verificada.",mine:false,date:Date().addingTimeInterval(-691200))]),
        .init(title:"Time de design",initials:"TD",color:4,group:true,messages:[.init(text:"Você criou este grupo.",mine:false,date:Date().addingTimeInterval(-1036800))]),
        .init(title:"Amigos e ideias",initials:"AI",color:3,group:true,messages:[.init(text:"Alguém adicionou você.",mine:false,date:Date().addingTimeInterval(-1641600))])
    ]
    func chat(_ id: UUID) -> Conversation? { conversations.first { $0.id == id } }
    static let incomingDemoID=UUID(uuidString:"0E7A62F2-3D3D-43FC-A9EE-CF05F4EE0249")!
    @Published private(set) var demoMessagePending=false
    @Published private(set) var typingConversationID:UUID?
    @Published private(set) var latestIncomingMessage:PixelIncomingMessageEvent?
    @Published var incomingNoticeOpenChatID:UUID?

    // Explicitly triggered local simulation. No network or actual contact is used.
    // Create an empty demo row only if needed, as a single committed change;
    // typing remains ephemeral and never changes unread counts or activity dates.
    func scheduleIncomingDemoMessage(){
        guard !demoMessagePending else{return}
        let id=Self.incomingDemoID
        if chat(id)==nil{
            var next=conversations
            next.insert(Conversation(id:id,title:"Teste de mensagens",initials:"TM",color:2,messages:[],lastActivityAt:Date()),at:0)
            guard persistHistory(next) else{return}
            conversations=next
        }
        guard chat(id)?.blocked != true else{return}
        demoMessagePending=true
        DispatchQueue.main.asyncAfter(deadline:.now()+PixelIncomingMessageMotion.typingDelay){[weak self] in
            guard let self,self.demoMessagePending,let target=self.chat(id),target.blocked != true,target.locked != true else{return}
            self.typingConversationID=id
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+PixelIncomingMessageMotion.simulationDelay){[weak self] in
            guard let self else{return}
            defer{
                self.typingConversationID=nil
                self.demoMessagePending=false
            }
            self.receiveIncomingMessage(Message(text:"Nova mensagem de demonstração.",mine:false),in:id)
        }
    }

    // Single receipt path: a successful commit updates the message, activity,
    // unread badge, list filter and native navbar from one conversation snapshot.
    @discardableResult func receiveIncomingMessage(_ message:Message,in id:UUID)->Bool{
        guard !message.mine,let target=chat(id),target.blocked != true,
              !target.messages.contains(where:{$0.id==message.id}) else{return false}
        let reading=activeChatID==id && chatScreenVisible && UIApplication.shared.applicationState == .active
        guard change(id,{c in
            c.messages.append(message)
            c.lastActivityAt=message.date
            c.unread=PixelIncomingMessageMotion.unreadAfterReceipt(previous:c.unread,manuallyUnread:c.manuallyUnread==true,reading:reading)
            c.manuallyUnread=false
        }) else{return false}
        if typingConversationID==id{typingConversationID=nil}
        if PixelIncomingMessageMotion.canNotify(reading:reading,blocked:target.blocked==true,locked:target.locked==true,archived:target.archived,muted:target.muted==true){
            latestIncomingMessage=PixelIncomingMessageEvent(conversationID:id,messageID:message.id)
        }
        return true
    }
    func markRead(_ id: UUID) { change(id) { $0.unread = 0; $0.manuallyUnread = false } }
    func markUnread(_ id:UUID){change(id){if $0.unread == 0 { $0.manuallyUnread = true }; $0.unread=max(1,$0.unread)}}
    func setLocked(_ id:UUID,_ locked:Bool){change(id){$0.locked=locked}}
    func setBlocked(_ id:UUID,_ blocked:Bool){guard chat(id)?.isPerson==true else{return};change(id){$0.blocked=blocked}}
    func toggleBlock(_ id:UUID){guard let c=chat(id) else{return};setBlocked(id,c.blocked != true)}
    func markSenderTrusted(_ id:UUID){guard chat(id)?.isUnknownSender==true,chat(id)?.blocked != true else{return};change(id){$0.trustedSender=true}}
    func reportSender(_ id:UUID,block:Bool){guard chat(id)?.isPerson==true else{return};change(id){$0.reportedAt=Date();if block{$0.blocked=true}}}
    var blockedContactIDs:Set<UUID>{Set(conversations.filter{$0.blocked==true && $0.isPerson}.map(\.id))}
    func setBlockedContacts(_ ids:Set<UUID>){for c in conversations where c.isPerson{if (c.blocked==true) != ids.contains(c.id){setBlocked(c.id,ids.contains(c.id))}}}
    func setGroupPreferences(_ id:UUID,_ value:DemoGroupPreferences){change(id){$0.groupPreferences=value}}
    @discardableResult func setSavePhotosPreference(_ id:UUID,_ value:String)->Bool{
        guard ["Padrão","Sempre","Nunca"].contains(value),let current=chat(id),
              current.group || current.isPerson,
              current.groupPreferences?.restricted != true else{return false}
        return change(id){conversation in
            if conversation.group{
                var prefs=conversation.groupPreferences ?? DemoGroupPreferences()
                prefs.savePhotos=value
                conversation.groupPreferences=prefs
            }else{
                conversation.contactSavePhotosPreference=value
            }
        }
    }
    func togglePin(_ id: UUID) {
        change(id) { chat in
            let pin = !chat.isPinned
            chat.pinned = pin
            chat.pinnedAt = pin ? Date() : nil
        }
    }
    func pinnedFirst(_ chats: [Conversation]) -> [Conversation] {
        let fixed = chats.enumerated().filter { $0.element.isPinned }.sorted {
            let a = $0.element.pinnedAt ?? .distantPast
            let b = $1.element.pinnedAt ?? .distantPast
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
        let recent = chats.enumerated().filter { !$0.element.isPinned }.sorted {
            // Keep equal-minute seed messages in their original order; an actual local
            // send/new conversation carries an exact activity stamp and moves to the top.
            func activity(_ chat: Conversation) -> Date {
                if let date = chat.lastActivityAt { return date }
                guard let date = chat.messages.last?.date else { return .distantPast }
                return Calendar.current.dateInterval(of: .minute, for: date)?.start ?? date
            }
            let a = activity($0.element), b = activity($1.element)
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
        return fixed + recent
    }
    func toggleFavorite(_ id: UUID) { change(id) { $0.favorite.toggle() } }
    func toggleMute(_ id:UUID){change(id){$0.muted = !($0.muted ?? false)}}
    func toggleArchive(_ id: UUID) { change(id) { $0.archived.toggle() } }
    func send(_ text: String, to id: UUID, replyingTo: Message? = nil,messageID:UUID=UUID()) -> Bool {
        let content = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard content.withCString({ pixel_validate_message($0) }), let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,(!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else { return false }
        return change(id) { $0.messages.append(Message(id:messageID,text: content, mine: true, replyToID: replyingTo?.kind=="recado" ? nil:replyingTo?.id, quotedText: replyingTo.map { chatReplySnippet($0) }, quotedMine: replyingTo?.mine)); $0.lastActivityAt = Date(); $0.unread = 0; $0.manuallyUnread = false }
    }
    func toggleReaction(_ reaction: String, message: UUID, in id: UUID) {
        change(id) { chat in
            if let i = chat.messages.firstIndex(where: { $0.id == message }) {
                chat.messages[i].reaction = chat.messages[i].reaction == reaction ? nil : reaction
            }
        }
    }
    func toggleStar(_ message:UUID,in id:UUID){change(id){if let index=$0.messages.firstIndex(where:{$0.id==message}){$0.messages[index].starred = !($0.messages[index].starred ?? false)}}}
    func reportMessageLocally(_ message:UUID,in id:UUID) {
        change(id) { chat in
            guard let i=chat.messages.firstIndex(where:{$0.id==message && !$0.mine}) else{return}
            chat.messages[i].reportedAt=Date()
        }
    }
    func setVoiceTranscript(_ text:String,message:UUID,in id:UUID) {
        change(id) { chat in
            guard let i=chat.messages.firstIndex(where:{$0.id==message && $0.kind=="voice"}) else{return}
            chat.messages[i].transcript=text
        }
    }
    func setMessageTranslation(_ text:String,language:String,message:UUID,in id:UUID) {
        change(id) { chat in
            guard let i=chat.messages.firstIndex(where:{$0.id==message}) else{return}
            if ["document","file"].contains(chat.messages[i].kind ?? ""),pixelDocumentCaption(chat.messages[i])==nil{return}
            if chat.messages[i].kind=="locationRequest"{return}
            chat.messages[i].translatedText=text
            chat.messages[i].translationLanguage=language
        }
    }
    func togglePinnedMessage(_ message:UUID,in id:UUID) {
        change(id) { chat in
            guard chat.messages.contains(where:{$0.id==message}) else{return}
            chat.pinnedMessageID = chat.pinnedMessageID==message ? nil:message
        }
    }
    func removeMessage(_ message: UUID, from id: UUID) { change(id) { chat in
        chat.messages.removeAll { $0.id == message }
        if chat.pinnedMessageID==message { chat.pinnedMessageID=nil }
    } }
    func deleteForEveryoneDemo(_ ids:Set<UUID>,from id:UUID) {
        change(id) { chat in
            for i in chat.messages.indices where ids.contains(chat.messages[i].id) && chat.messages[i].mine {
                let old=chat.messages[i]
                chat.messages[i]=Message(id:old.id,text:"Você apagou esta mensagem",mine:true,date:old.date,kind:"deleted")
                if chat.pinnedMessageID==old.id { chat.pinnedMessageID=nil }
            }
        }
    }
    func setQRProfileID(_ id:UUID,_ remote:UUID){change(id){$0.qrProfileID=remote}}
    func validBroadcastRecipients(_ ids:Set<UUID>)->[UUID]{
        Array(conversations.filter{ids.contains($0.id) && $0.isPerson && !$0.isUnknownSender && $0.blocked != true && !$0.title.hasPrefix("Minhas notas")}.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}.prefix(256).map(\.id))
    }
    func createBroadcast(_ ids:Set<UUID>)->UUID?{
        let valid=validBroadcastRecipients(ids)
        guard !valid.isEmpty else{return nil}
        let count=conversations.filter(\.isBroadcast).count+1
        let item=Conversation(title:"Lista de transmissão \(count)",initials:"T",color:2,messages:[],broadcastRecipientIDs:valid,lastActivityAt:Date())
        conversations.insert(item,at:0);return save() ? item.id:nil
    }
    func updateBroadcast(_ id:UUID, recipients:Set<UUID>){
        guard chat(id)?.isBroadcast==true else{return}
        let valid=validBroadcastRecipients(recipients)
        guard !valid.isEmpty else{return}
        change(id){$0.broadcastRecipientIDs=valid}
    }
    // All media is stored locally in the selected chat only; no fan-out,
    // network request or delivery receipt. JPEG/AAC limits bound each message.
    func sendDemoGIF(_ source:Message,to id:UUID)->Bool{
        guard source.kind=="gif",let index=source.demoMediaIndex,let target=chat(id),
              target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        return change(id){$0.messages.append(Message(text:"",mine:true,kind:"gif",demoMediaIndex:index));$0.lastActivityAt=Date()}
    }
    func sendSticker(_ data:Data?,assetID:UUID?,audio:Data?=nil,duration:Int?=nil,to id:UUID)->Bool{
        guard (data?.count ?? 0)<=1_500_000,(audio?.count ?? 0)<=2_500_000,
              let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        return change(id){
            $0.messages.append(Message(text:"",mine:true,kind:"sticker",duration:duration,photoJPEG:data,recordedAudio:audio,stickerID:assetID))
            $0.lastActivityAt=Date()
        }
    }
    func sendLocalAttachment(_ message:Message,to id:UUID)->Bool{
        guard message.mine,let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        if message.kind=="poll"{
            guard let poll=message.pollMetadata,
                  PixelPollMetadata.validCreation(question:poll.question,options:poll.options) else{return false}
        }
        return change(id){$0.messages.append(message);$0.lastActivityAt=Date()}
    }
    func toggleLocalPollVote(message:UUID,in id:UUID,option:Int){
        change(id){chat in
            guard chat.blocked != true,chat.groupPreferences?.leftGroup != true,
                  let index=chat.messages.firstIndex(where:{$0.id==message && $0.kind=="poll"}),
                  var poll=chat.messages[index].pollMetadata,poll.options.indices.contains(option) else{return}
            poll.toggleVote(option)
            chat.messages[index].pollMetadata=poll
        }
    }
    func sendMediaAlbum(_ items:[PixelAlbumMedia],text:String="",to id:UUID)->Bool{
        guard items.count>=2,PixelAlbumMedia.validBatch(items),let target=chat(id),target.blocked != true,
              target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        let date=Date()
        let stored=items.map{item in var copy=item;copy.id=UUID();return copy}
        return change(id){chat in
            chat.messages.append(Message(text:String(text.prefix(4000)),mine:true,date:date,kind:"album",albumMedia:stored))
            chat.lastActivityAt=date
        }
    }
    func sendPhoto(_ data:Data,text:String="",to id:UUID,liveMotion:PixelVideoMedia?=nil)->Bool{
        guard !data.isEmpty,data.count<=1_500_000,let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,(!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        if let liveMotion,liveMotion.url==nil{return false}
        return change(id){$0.messages.append(Message(text:String(text.prefix(4000)),mine:true,kind:"photo",photoJPEG:data,livePhotoMotion:liveMotion));$0.lastActivityAt=Date()}
    }
    func sendVideo(_ movie:PixelVideoMedia,text:String="",to id:UUID,videoNote:Bool=false)->Bool{
        guard movie.url != nil,(!videoNote || movie.duration<=60),let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        return change(id){$0.messages.append(Message(text:String(text.prefix(4000)),mine:true,kind:"video",duration:movie.duration,photoJPEG:movie.thumbnail,videoMedia:movie,videoNote:videoNote ? true:nil));$0.lastActivityAt=Date()}
    }
    func sendRecording(_ data:Data,duration:Int,to id:UUID,replyingTo:Message?=nil)->Bool{
        guard !data.isEmpty,data.count<=2_500_000,duration>0,duration<=120,let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,(!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        return change(id){$0.messages.append(Message(text:"",mine:true,kind:"voice",duration:duration,replyToID:replyingTo?.kind=="recado" ? nil:replyingTo?.id,quotedText:replyingTo.map{chatReplySnippet($0)},quotedMine:replyingTo?.mine,recordedAudio:data));$0.lastActivityAt=Date()}
    }
    // Camera share is an explicit, bounded all-or-nothing local transaction.
    // Only changed conversation/message rows are written.
    func canShareCameraMedia(to target:Conversation)->Bool{
        target.locked != true && target.blocked != true && !target.isUnknownSender &&
        target.groupPreferences?.leftGroup != true &&
        (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty)
    }
    func saveCapturedMedia(_ media:PixelCapturedMedia,caption:String,to ids:Set<UUID>)->Bool{
        guard !ids.isEmpty,ids.count<=8 else{return false}
        let allowed=Set(conversations.filter{canShareCameraMedia(to:$0)}.map(\.id))
        guard ids.isSubset(of:allowed) else{return false}
        let text=String(caption.prefix(4000))
        let date=Date()
        var updated=conversations
        for index in updated.indices where ids.contains(updated[index].id){
            switch media{
            case .photo(let data):
                guard !data.isEmpty,data.count<=1_500_000 else{return false}
                updated[index].messages.append(Message(text:text,mine:true,date:date,kind:"photo",photoJPEG:data))
            case .video(let movie):
                guard movie.url != nil,movie.bytes>0,movie.bytes<=100_000_000 else{return false}
                updated[index].messages.append(Message(text:text,mine:true,date:date,kind:"video",duration:movie.duration,photoJPEG:movie.thumbnail,videoMedia:movie))
            }
            updated[index].lastActivityAt=date
        }
        guard persistHistory(updated) else{return false}
        conversations=updated
        return true
    }
    func sendLocationRequest(to id:UUID)->Bool{
        guard let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        let recipient=target.title.hasPrefix("Minhas notas") ? "Você":String(target.title.prefix(120))
        let request=PixelLocationRequestMetadata(recipientName:recipient)
        return change(id){chat in
            chat.messages.append(Message(text:"Pedido de localização",mine:true,kind:"locationRequest",locationRequestMetadata:request))
            chat.lastActivityAt=Date()
        }
    }
    func cancelLocationRequest(_ message:UUID,in id:UUID){
        change(id){chat in
            guard let index=chat.messages.firstIndex(where:{$0.id==message && $0.kind=="locationRequest" && $0.mine}),
                  var request=chat.messages[index].locationRequestMetadata,!request.isCancelled else{return}
            request.cancelledAt=Date()
            chat.messages[index].locationRequestMetadata=request
        }
    }
    func sendLiveLocationSimulation(_ fix:PixelLocationFix,preview:Data?,duration:PixelLiveLocationDuration,caption:String,to id:UUID)->Bool{
        guard fix.latitude.isFinite,fix.longitude.isFinite,(-90.0...90.0).contains(fix.latitude),(-180.0...180.0).contains(fix.longitude),
              let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,
              (!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        let now=Date()
        let bytes=preview.flatMap{!$0.isEmpty && $0.count<=PixelLocationMapSnapshotter.maxBytes ? $0:nil}
        let text=String(caption.prefix(4000))
        return change(id){chat in
            chat.messages.append(Message(text:text,mine:true,date:now,kind:"liveLocation",locationLatitude:fix.latitude,locationLongitude:fix.longitude,locationPreviewJPEG:bytes,locationAccuracy:fix.horizontalAccuracy,liveLocationMetadata:.init(duration:duration,startedAt:now)))
            chat.lastActivityAt=now
        }
    }
    func stopLiveLocationSimulation(_ message:UUID,in id:UUID){
        change(id){chat in
            guard let index=chat.messages.firstIndex(where:{$0.id==message && $0.kind=="liveLocation" && $0.mine}),
                  var live=chat.messages[index].liveLocationMetadata,live.isActive() else{return}
            live.stoppedAt=Date();chat.messages[index].liveLocationMetadata=live
        }
    }
    func sendLocation(_ latitude:Double,longitude:Double,to id:UUID,preview:Data?=nil,accuracy:Double?=nil)->Bool{
        guard latitude.isFinite,longitude.isFinite,(-90.0...90.0).contains(latitude),(-180.0...180.0).contains(longitude),let target=chat(id),target.blocked != true,target.groupPreferences?.leftGroup != true,(!target.isBroadcast || !validBroadcastRecipients(Set(target.broadcastRecipientIDs ?? [])).isEmpty) else{return false}
        let text=String(format:"%.5f, %.5f",latitude,longitude)
        let bounded=preview.flatMap{!$0.isEmpty && $0.count<=PixelLocationMapSnapshotter.maxBytes ? $0:nil}
        let knownAccuracy=accuracy.flatMap{$0.isFinite && $0>=0 ? $0:nil}
        return change(id){$0.messages.append(Message(text:"Localização: "+text,mine:true,kind:"location",locationLatitude:latitude,locationLongitude:longitude,locationPreviewJPEG:bounded,locationAccuracy:knownAccuracy));$0.lastActivityAt=Date()}
    }
    func saveLocationPreview(_ data:Data,message:UUID,in id:UUID){
        guard !data.isEmpty,data.count<=PixelLocationMapSnapshotter.maxBytes else{return}
        change(id){chat in
            guard let index=chat.messages.firstIndex(where:{$0.id==message && $0.kind=="location" && $0.locationPreviewJPEG==nil && $0.locationLatitude != nil && $0.locationLongitude != nil}) else{return}
            chat.messages[index].locationPreviewJPEG=data
        }
    }
    func marketplaceSellerConversation(id: UUID, name: String) -> UUID? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              !(defaults.stringArray(forKey: "pixel.demo.blockedDeletedContacts") ?? []).contains(id.uuidString) else { return nil }
        if let existing = chat(id) {
            return existing.isPerson && existing.blocked != true ? existing.id : nil
        }
        let conversation = Conversation(id: id, title: clean + " (demonstração)", initials: pixelProfileInitials(clean),
                                        color: conversations.count % 5, messages: [], lastActivityAt: Date())
        conversations.insert(conversation, at: 0)
        return save() ? id : nil
    }
    func createConversation(_ name: String, isGroup: Bool = false) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines); guard !name.isEmpty else { return nil }
        let initials = name.split(separator: " ").prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
        let chat = Conversation(title: name, initials: initials, color: conversations.count % 5, group: isGroup, messages: [], lastActivityAt: Date())
        conversations.insert(chat, at: 0); return save() ? chat.id:nil
    }
    func updateName(_ id: UUID, name: String) { let clean=name.trimmingCharacters(in:.whitespacesAndNewlines); guard !clean.isEmpty else{return}; change(id){$0.title=clean;$0.initials=clean.split(separator:" ").prefix(2).map{String($0.prefix(1))}.joined().uppercased()} }
    func updateContact(_ id: UUID, name: String, phone: String?, username: String?, birthday: Date?, birthdayYearKnown:Bool?=nil) { updateName(id,name:name); change(id){$0.phone=phone;$0.username=username;$0.birthday=birthday;$0.birthdayYearKnown=birthday == nil ? nil:birthdayYearKnown;if $0.isUnknownSender{$0.unknownSender=false;$0.trustedSender=true}} }
    func deleteConversation(_ id: UUID) {
        let media=chat(id)?.messages.flatMap(\.allVideoMedia) ?? []
        let documents=chat(id)?.messages.compactMap(\.documentMetadata) ?? []
        conversations.removeAll { $0.id == id }
        guard save() else{return}
        releaseUnreferencedVideos(media)
        releaseUnreferencedDocuments(documents)
    }
    func deleteAndBlockConversation(_ id: UUID) {
        guard let chat = chat(id) else { return }
        guard chat.isPerson else{deleteConversation(id);return}
        // A local demonstration only: retain the blocked identity after removal.
        let key = chat.phone?.filter(\.isNumber) ?? chat.id.uuidString
        var blocked = defaults.stringArray(forKey: "pixel.demo.blockedDeletedContacts") ?? []
        if !blocked.contains(key) { blocked.append(key) }
        defaults.set(blocked, forKey: "pixel.demo.blockedDeletedContacts")
        deleteConversation(id)
    }
    func clearConversation(_ id: UUID) { change(id){$0.messages.removeAll();$0.unread=0;$0.manuallyUnread=false;$0.pinnedMessageID=nil} }
    @discardableResult private func change(_ id: UUID, _ body: (inout Conversation) -> Void)->Bool {
        guard let index = conversations.firstIndex(where: {$0.id == id}) else { return false }
        let previous=conversations[index]
        var updated=previous
        body(&updated)
        guard updated != previous else{return true}
        var next=conversations;next[index]=updated
        guard persistHistory(next) else{return false}
        conversations=next
        if previous.messages != updated.messages{
            let oldVideos=previous.messages.flatMap(\.allVideoMedia)
            let oldDocuments=previous.messages.compactMap(\.documentMetadata)
            let remaining=Set(updated.messages.flatMap(\.allVideoMedia).map(\.id))
            let remainingDocs=Set(updated.messages.compactMap{$0.documentMetadata?.localID})
            releaseUnreferencedVideos(oldVideos.filter{!remaining.contains($0.id)})
            releaseUnreferencedDocuments(oldDocuments.filter{item in item.localID.map{!remainingDocs.contains($0)} ?? false})
        }
        return true
    }
    private func releaseUnreferencedDocuments(_ removed:[PixelDocumentMetadata]){
        guard !removed.isEmpty else{return}
        let used=Set(conversations.flatMap{$0.messages.compactMap{$0.documentMetadata?.localID}})
        for item in removed {if let id=item.localID,!used.contains(id){item.removeLocal()}}
    }
    private func releaseUnreferencedVideos(_ removed:[PixelVideoMedia]){
        guard !removed.isEmpty else{return}
        let used=Set(conversations.flatMap{$0.messages.flatMap(\.allVideoMedia).map(\.id)})
        for movie in removed where !used.contains(movie.id){PixelVideoFiles.removeDraft(movie)}
    }
    private func restoreHistory(at customURL:URL?){
        // Legacy is retained until the new database is committed and read back.
        // Once migration succeeds it must not become a stale second history.
        let legacy=defaults.data(forKey:"pixel.chats.v1")
        do{
            let url:URL
            if let customURL{url=customURL}
            else{
                let directory=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
                url=directory.appendingPathComponent("PixelHistory",isDirectory:true).appendingPathComponent("history.sqlite3")
            }
            let database=try PixelChatDatabase(url:url)
            let restored:[Conversation]
            if let existing=try database.load(){restored=existing}
            else{
                let source=try legacy.map{try JSONDecoder().decode([Conversation].self,from:$0)} ?? Self.demo
                try database.commit(previous:[],current:source)
                guard let verified=try database.load(),verified==source else{throw PixelChatDatabase.StorageError(operation:"migration verification")}
                restored=verified
            }
            historyDatabase=database;committedHistory=restored;conversations=restored
            if legacy != nil{defaults.removeObject(forKey:"pixel.chats.v1")}
        }catch{
            // Never overwrite a history that cannot be opened. Preserve its file
            // and any legacy data; show a visible error instead of seeding demos.
            committedHistory=(legacy.flatMap{try? JSONDecoder().decode([Conversation].self,from:$0)}) ?? []
            conversations=committedHistory
            historyStorageError=true
        }
    }
    private func persistHistory(_ next:[Conversation])->Bool{
        guard let historyDatabase else{historyStorageError=true;return false}
        guard next != committedHistory else{return true}
        do{try historyDatabase.commit(previous:committedHistory,current:next);committedHistory=next;return true}
        catch{historyStorageError=true;return false}
    }
    @discardableResult private func save()->Bool{
        if persistHistory(conversations){return true}
        conversations=committedHistory;return false
    }
    private func saveProfile() { if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: "pixel.profile.v1") } }
}
