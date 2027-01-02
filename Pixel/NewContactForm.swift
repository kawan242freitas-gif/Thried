import SwiftUI
import Foundation

private struct PixelContactCloseAnchor:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?=nil
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){value=nextValue() ?? value}
}

/// Local contact editor used by New Conversation and group-member pickers.
/// QR capture is explicit; device-contact saving is opt-in and on-device only.
struct NewContactForm:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var pixelGreen
    let existingID:UUID?
    var initialName:String
    var initialPhone:String?
    var initialUsername:String?
    var sharedCardMode:Bool
    @State private var deleteConfirm=false
    var onSave:(UUID)->Void

    @State private var firstName=""
    @State private var lastName=""
    @State private var phone=""
    @State private var country=PixelContactCountry.brazil
    @State private var phoneAdded=true
    @State private var usernameAdded=false
    @State private var username=""
    @State private var birthdayAdded=false
    @State private var day=0
    @State private var month=0
    @State private var year=0 // 0 = optional year is not specified
    @State private var loaded=false
    @State private var original:ContactDraft?
    @State private var selectingCountry=false
    @State private var syncDevice=false
    @State private var saving=false
    @State private var deviceResult:PixelDeviceContactResult?
    @State private var qrProfileID:UUID?
    @State private var saveError=false
    @State private var showQR=false
    @State private var discard=false
    @ScaledMetric(relativeTo:.body) private var discardMenuHeight:CGFloat=132

    init(existingID:UUID?=nil,initialName:String="",initialPhone:String?=nil,initialUsername:String?=nil,sharedCardMode:Bool=false,onSave:@escaping(UUID)->Void={_ in}) {
        self.existingID=existingID
        self.initialName=initialName
        self.initialPhone=initialPhone
        self.initialUsername=initialUsername
        self.sharedCardMode=sharedCardMode
        self.onSave=onSave
    }
    private let cardColor=accountSheetCard
    private var fullName:String {
        [firstName,lastName].map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}.joined(separator:" ")
    }
    private var cleanPhone:String {
        guard phoneAdded else{return ""}
        let digits=phone.filter(\.isNumber)
        return digits.isEmpty ? "":country.dial+(country.dial=="+" ? "":" ")+digits
    }
    private var cleanUsername:String {
        guard usernameAdded else{return ""}
        return String(username.trimmingCharacters(in:.whitespacesAndNewlines).drop(while:{$0=="@"}))
    }
    private var birthdayDate:Date? {
        guard birthdayAdded,day>0,month>0 else{return nil}
        return Calendar(identifier:.gregorian).date(from:DateComponents(year:year==0 ? 2000:year,month:month,day:day))
    }
    private var invalidBirthday:Bool {birthdayDate.map{year != 0 && $0>Date()} ?? false}
    private var canSave:Bool {!fullName.isEmpty && !invalidBirthday && !saving && deviceResult==nil}
    private var dirty:Bool { original != nil && original != draft }
    private var draft:ContactDraft {
        ContactDraft(first:firstName,last:lastName,phone:phone,country:country.name,phoneAdded:phoneAdded,username:username,usernameAdded:usernameAdded,birthdayAdded:birthdayAdded,day:day,month:month,year:year,syncDevice:syncDevice,qrProfileID:qrProfileID)
    }
    private var knownPhone:Bool{
        let digits=cleanPhone.filter(\.isNumber)
        guard digits.count>=6 else{return false}
        return model.profile.phone?.filter(\.isNumber)==digits || model.conversations.contains{$0.id != existingID && $0.phone?.filter(\.isNumber)==digits}
    }
    private var knownUsername:Bool{
        let value=cleanUsername.lowercased()
        guard !value.isEmpty else{return false}
        return String(model.profile.handle.drop(while:{$0=="@"})).lowercased()==value || model.conversations.contains{$0.id != existingID && $0.username.map{String($0.drop(while:{$0=="@"})).lowercased()}==value}
    }
    private var currentYear:Int { Calendar(identifier:.gregorian).component(.year,from:Date()) }
    private var dayCount:Int {
        guard month>0 else{return 31}
        let calendar=Calendar(identifier:.gregorian)
        guard let date=calendar.date(from:DateComponents(year:year==0 ? 2000:year,month:month,day:1)) else{return 31}
        return calendar.range(of:.day,in:.month,for:date)?.count ?? 31
    }
    private let months=["Janeiro","Fevereiro","Março","Abril","Maio","Junho","Julho","Agosto","Setembro","Outubro","Novembro","Dezembro"]

    var body:some View {
        VStack(spacing:0) {
            AccountHeaderLayout{
                // Reserve the exact native close-control size. The persistent
                // glass button is rendered at this measured anchor.
                Color.clear.frame(width:44,height:44)
                    .anchorPreference(key:PixelContactCloseAnchor.self,value:.bounds){$0}
                    .accessibilityHidden(true)
                Text(sharedCardMode && existingID != nil ? "Editar contato":"Novo contato")
                    .font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Button(action:save){
                    AccountGlyph(icon:.check,color:canSave ? .black:Color(white:0.68),size:25)
                        .frame(width:44,height:44)
                        .background(canSave ? pixelGreen:pixelSurface(0.24),in:Circle())
                }.buttonStyle(.plain).disabled(!canSave).accessibilityLabel("Salvar novo contato")
            }.padding(.horizontal,16).padding(.top,15)
                .background(PixelNativeBackGestureBridge().frame(width:0,height:0))
            ScrollView {
                VStack(alignment:.leading,spacing:32){
                    VStack(spacing:0){
                        TextField("Nome",text:$firstName)
                            .textContentType(.givenName).textInputAutocapitalization(.words)
                            .font(.body).padding(.horizontal,20).padding(.vertical,10).frame(minHeight:44)
                        separator
                        TextField("Sobrenome",text:$lastName)
                            .textContentType(.familyName).textInputAutocapitalization(.words)
                            .font(.body).padding(.horizontal,20).padding(.vertical,10).frame(minHeight:44)
                    }.background(cardColor,in:RoundedRectangle(cornerRadius:23,style:.continuous))
                    phoneSection
                    usernameSection
                    birthdaySection
                    if sharedCardMode,existingID != nil{
                        Button{deleteConfirm=true}label:{Text("Apagar contato").foregroundStyle(Color.red).font(.system(size:17)).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).frame(minHeight:44).background(pixelSurface(0.16),in:Capsule())}.buttonStyle(.plain)
                    }
                    if existingID==nil && !sharedCardMode {
                        Button{showQR=true}label:{
                            Label("Adicionar por QR code",systemImage:"qrcode.viewfinder")
                                .font(.body.weight(.medium))
                                .foregroundStyle(pixelGreen)
                                .frame(maxWidth:.infinity,minHeight:44)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal,16).padding(.top,13).padding(.bottom,30)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }
            .overlayPreferenceValue(PixelContactCloseAnchor.self){anchor in
                GeometryReader{proxy in
                    if let anchor{
                        let rect=proxy[anchor]
                        let width=min(250,max(44,proxy.size.width-rect.minX-16))
                        ZStack(alignment:.topLeading){
                            if discard{
                                Color.black.opacity(0.001).ignoresSafeArea()
                                    .contentShape(Rectangle())
                                    .onTapGesture{discard=false}
                                    .accessibilityHidden(true)
                            }
                            PixelGlassMorphMenu(expanded:$discard,menuWidth:width,menuHeight:discardMenuHeight,
                                anchor:.topLeading,glyph:25,label:"Fechar",triggerIcon:"xmark",onTrigger:{
                                    if saving || deviceResult != nil{return}
                                    if dirty{discard=true}else{dismiss()}
                                }){
                                VStack(alignment:.center,spacing:14){
                                    Text("Descartar mudanças?").font(.body)
                                        .multilineTextAlignment(.center)
                                        .accessibilityAddTraits(.isHeader)
                                    Button{
                                        discard=false
                                        dismiss()
                                    }label:{
                                        Text("Descartar mudanças")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(pixelAdaptiveColor(dark:0xFF7B7D,light:0xC51E2D))
                                            .lineLimit(2).multilineTextAlignment(.center)
                                            .padding(.horizontal,10).padding(.vertical,8)
                                            .frame(maxWidth:.infinity,minHeight:46)
                                            .background(pixelInk.opacity(0.15),in:Capsule())
                                    }.buttonStyle(.plain)
                                }.padding(16)
                                    .accessibilityAction(.escape){discard=false}
                            }
                            .frame(width:rect.width,height:rect.height,alignment:.topLeading)
                            .position(x:rect.midX,y:rect.midY)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                    }
                }
            }
            .background(accountSheetBackground.ignoresSafeArea())
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(38)
            .interactiveDismissDisabled(dirty || saving || deviceResult != nil)
            .overlay{
                if saving{
                    Color.black.opacity(0.5).ignoresSafeArea()
                    VStack(spacing:12){
                        ProgressView().tint(pixelInk)
                        Text("Salvando no app Contatos…").font(.subheadline)
                    }.padding(22).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
                }
            }
            .onAppear(perform:loadDraft)
            .onChange(of:month){_,_ in if day>dayCount {day=dayCount} }
            .onChange(of:year){_,_ in if day>dayCount {day=dayCount} }
            .alert("Contatos do dispositivo",isPresented:Binding(get:{deviceResult != nil},set:{if !$0{deviceResult=nil}})){
                Button("OK"){deviceResult=nil;commitLocal()}
            }message:{Text((deviceResult?.message ?? "")+" O contato também será salvo localmente no Pixel.")}
            .alert("Não foi possível salvar",isPresented:$saveError){Button("OK",role:.cancel){}}message:{
                Text("Verifique se o contato já está salvo e tente novamente.")
            }
            .alert("Deseja apagar o contato?",isPresented:$deleteConfirm){
                Button("Apagar",role:.destructive){if let existingID{model.deleteConversation(existingID)};dismiss()}
                Button("Cancelar",role:.cancel){}
            }message:{Text("O contato e sua conversa serão apagados somente do Pixel neste dispositivo.")}
            .sheet(isPresented:$selectingCountry){PixelCountryPicker(selected:$country)}
            .fullScreenCover(isPresented:$showQR){
                PixelQRScanner(onContact:{contact in
                    let parts=contact.name.split(separator:" ",maxSplits:1).map(String.init)
                    firstName=parts.first ?? contact.name
                    lastName=parts.count>1 ? parts[1]:""
                    username=contact.handle
                    usernameAdded = !username.isEmpty
                    qrProfileID=contact.id
                })
            }
    }

    @ViewBuilder private var phoneSection:some View {
        if phoneAdded {
            VStack(spacing:0) {
                HStack(spacing:7) {
                    removeButton(label:"Remover telefone"){phoneAdded=false;phone="";syncDevice=false}
                    Button{selectingCountry=true}label:{
                        HStack(spacing:4){
                            Text(country.flag).font(.system(size:19))
                            Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)).foregroundStyle(pixelMuted)
                        }.frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("País: "+country.name)
                    Rectangle().fill(pixelInk.opacity(0.10)).frame(width:0.5,height:44)
                    Text(country.dial).font(.body)
                        .foregroundStyle(pixelInk)
                        .accessibilityLabel("Código do país "+country.dial)
                    TextField(country.dial=="+" ? "Código e telefone":"(00) 00000-0000",text:$phone)
                        .font(.body).keyboardType(.phonePad).textContentType(.telephoneNumber)
                        .accessibilityLabel("Número de telefone")
                        .onChange(of:phone){_,value in
                            let clean=String(value.filter{"0123456789 ()-".contains($0)}.prefix(20))
                            if clean != value {phone=clean}
                        }
                    if sharedCardMode && existingID==nil && knownPhone{Image(systemName:"checkmark.circle.fill").font(.system(size:20)).foregroundStyle(pixelGreen)}
                }.padding(.horizontal,10).frame(minHeight:48)
                if sharedCardMode && existingID==nil && knownPhone{Text("Este número está nos seus dados locais do Pixel.").font(.footnote).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(.leading,62).padding(.trailing,12).padding(.bottom,12)}
                separator
                Toggle(isOn:$syncDevice){
                    VStack(alignment:.leading,spacing:4){
                        Text("Sincronizar número com o dispositivo").font(.body).foregroundStyle(pixelInk)
                        Text(syncDevice ? "O app Contatos será acessado ao salvar.":"Salvar somente no Pixel").font(.footnote).foregroundStyle(pixelMuted)
                    }.fixedSize(horizontal:false,vertical:true)
                }.tint(pixelGreen).padding(.horizontal,18).padding(.vertical,11).frame(minHeight:56)
            }.background(cardColor,in:RoundedRectangle(cornerRadius:23,style:.continuous))
        }else{
            addRow("Adicionar telefone"){phoneAdded=true}
        }
    }
    @ViewBuilder private var usernameSection:some View {
        if usernameAdded{
            VStack(spacing:0){
            HStack(spacing:10){
                removeButton(label:"Remover nome de usuário"){usernameAdded=false;username=""}
                Text("@").font(.title3).foregroundStyle(pixelMuted)
                TextField("Nome de usuário",text:$username)
                    .font(.body).textContentType(.username).autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onChange(of:username){_,value in
                        let clean=String(value.filter{!$0.isWhitespace && $0 != "@"}.prefix(40))
                        if value != clean{username=clean}
                    }
                if sharedCardMode && existingID==nil && knownUsername{Image(systemName:"checkmark.circle.fill").font(.system(size:20)).foregroundStyle(pixelGreen)}
            }.padding(.horizontal,10).frame(minHeight:48)
            if sharedCardMode && existingID==nil && knownUsername{Text("Este nome de usuário está nos seus dados locais do Pixel.").font(.footnote).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(.leading,62).padding(.trailing,12).padding(.bottom,12)}
            }.background(cardColor,in:RoundedRectangle(cornerRadius:23))
        }else{
            addRow("Adicionar nome de usuário"){usernameAdded=true}
        }
    }
    @ViewBuilder private var birthdaySection:some View {
        if birthdayAdded {
            VStack(spacing:0) {
                HStack(spacing:10){
                    removeButton(label:"Remover data de nascimento"){
                        birthdayAdded=false;day=0;month=0;year=0
                    }
                    Text("Data de nascimento").font(.body)
                    Spacer()
                }.padding(.horizontal,10).frame(minHeight:48)
                separator
                GeometryReader{geo in
                    let width=max(0,geo.size.width-10)
                    HStack(spacing:0){
                        Picker("Dia",selection:$day){
                            Text("Dia").tag(0)
                            ForEach(1...dayCount,id:\.self){Text(String($0)).tag($0)}
                        }.pickerStyle(.wheel).frame(width:width*0.23).clipped()
                        Picker("Mês",selection:$month){
                            Text("Mês").tag(0)
                            ForEach(Array(months.enumerated()),id:\.offset){index,label in
                                Text(label).font(.system(size:15)).tag(index+1)
                            }
                        }.pickerStyle(.wheel).frame(width:width*0.43).clipped()
                        Picker("Ano (opcional)",selection:$year){
                            Text("Ano").tag(0)
                            ForEach(Array((1900...currentYear).reversed()),id:\.self){Text(String($0)).tag($0)}
                        }.pickerStyle(.wheel).frame(width:width*0.34).clipped()
                    }.frame(maxWidth:.infinity)
                }.frame(height:145)
                Text(invalidBirthday ? "Escolha uma data de nascimento válida.":"Ano opcional").font(.footnote).foregroundStyle(invalidBirthday ? .red:pixelMuted)
                    .padding(.bottom,12)
            }.background(cardColor,in:RoundedRectangle(cornerRadius:23,style:.continuous))
        }else{
            addRow("Adicionar data de nascimento"){birthdayAdded=true}
        }
    }

    private var separator:some View{
        Rectangle().fill(pixelInk.opacity(0.10)).frame(height:0.5).padding(.horizontal,20)
    }
    private func removeButton(label:String,action:@escaping()->Void)->some View{
        Button(action:action){
            Image(systemName:"minus.circle.fill")
                .font(.system(size:25))
                .foregroundStyle(Color(red:1,green:0.26,blue:0.29))
                .frame(width:44,height:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private func addRow(_ label:String,action:@escaping()->Void)->some View {
        Button(action:action){
            HStack(spacing:13){
                Image(systemName:"plus.circle.fill")
                    .font(.system(size:25)).foregroundStyle(pixelGreen)
                    .frame(width:40,height:44)
                Text(label).font(.body).foregroundStyle(pixelInk).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
            }.padding(.horizontal,10).padding(.vertical,2)
                .frame(minHeight:48)
                .background(cardColor,in:Capsule())
                .contentShape(Capsule())
        }.buttonStyle(.plain)
    }
    private func loadDraft(){
        guard !loaded else{return};loaded=true
        if let existingID,let c=model.chat(existingID){
            if !c.isUnknownSender {
                let parts=c.title.split(separator:" ",maxSplits:1).map(String.init)
                firstName=parts.first ?? "";lastName=parts.count>1 ? parts[1]:""
            }
            if let storedPhone=c.phone,!storedPhone.isEmpty{
                let digits=storedPhone.filter(\.isNumber)
                if storedPhone.hasPrefix("+"),let matched=PixelContactCountry.all.sorted(by:{$0.dial.count>$1.dial.count}).first(where:{digits.hasPrefix(String($0.dial.dropFirst()))}){
                    country=matched;phone=String(digits.dropFirst(matched.dial.count-1))
                }else{phone=storedPhone}
            }
            username=c.username ?? "";usernameAdded = !username.isEmpty;qrProfileID=c.qrProfileID
            if let birthday=c.birthday{
                birthdayAdded=true
                let parts=Calendar(identifier:.gregorian).dateComponents([.day,.month,.year],from:birthday)
                day=parts.day ?? 0;month=parts.month ?? 0;year=c.birthdayYearKnown == false ? 0:(parts.year ?? 0)
            }
        }else{
            firstName=initialName
            if let initialPhone,!initialPhone.isEmpty{
                let digits=initialPhone.filter(\.isNumber)
                if initialPhone.hasPrefix("+"),let matched=PixelContactCountry.all.sorted(by:{$0.dial.count>$1.dial.count}).first(where:{digits.hasPrefix(String($0.dial.dropFirst()))}){
                    country=matched;phone=String(digits.dropFirst(matched.dial.count-1))
                }else{phone=digits}
            }else if sharedCardMode{phoneAdded=false}
            username=String((initialUsername ?? "").drop(while:{$0=="@"}));usernameAdded = !username.isEmpty
        }
        if sharedCardMode,country.dial=="+55"{
            let digits=phone.filter(\.isNumber)
            if digits.count==10 || digits.count==11{
                let area=String(digits.prefix(2)),suffix=String(digits.suffix(4))
                let middle=String(digits.dropFirst(2).dropLast(4))
                phone=area+" "+middle+"-"+suffix
            }
        }
        original=draft
    }
    private func save(){
        guard canSave else{return}
        guard !isDuplicateQR else{saveError=true;return}
        guard syncDevice else{commitLocal();return}
        let birthdayComponents:DateComponents?=birthdayDate == nil ? nil:DateComponents(year:year==0 ? nil:year,month:month,day:day)
        let first=firstName,last=lastName,number=cleanPhone
        saving=true
        Task{
            let result=await PixelDeviceContacts.save(firstName:first,lastName:last,phone:number,birthday:birthdayComponents)
            saving=false
            deviceResult=result
        }
    }
    private var isDuplicateQR:Bool{
        guard let qrProfileID else{return false}
        return model.conversations.contains{$0.id != existingID && $0.qrProfileID==qrProfileID}
    }
    private func commitLocal(){
        guard !fullName.isEmpty,!invalidBirthday,!isDuplicateQR else{saveError=true;return}
        let contactID:UUID
        if let existingID {contactID=existingID}
        else{guard let new=model.createConversation(fullName) else{saveError=true;return};contactID=new}
        model.updateContact(contactID,name:fullName,phone:cleanPhone.isEmpty ? nil:cleanPhone,
            username:cleanUsername.isEmpty ? nil:cleanUsername,birthday:birthdayDate,
            birthdayYearKnown:birthdayDate == nil ? nil:year != 0)
        if let qrProfileID{model.setQRProfileID(contactID,qrProfileID)}
        dismiss()
        onSave(contactID)
    }
}
private struct ContactDraft:Equatable {
    var first:String;var last:String;var phone:String;var country:String;var phoneAdded:Bool
    var username:String;var usernameAdded:Bool;var birthdayAdded:Bool
    var day:Int;var month:Int;var year:Int;var syncDevice:Bool;var qrProfileID:UUID?
}
private struct PixelContactCountry:Identifiable,Equatable {
    let flag:String;let name:String;let dial:String
    var id:String{name}
    static let brazil=PixelContactCountry(flag:"🇧🇷",name:"Brasil",dial:"+55")
    static let all:[PixelContactCountry]=[
        brazil,
        .init(flag:"🇦🇷",name:"Argentina",dial:"+54"),.init(flag:"🇦🇺",name:"Austrália",dial:"+61"),
        .init(flag:"🇧🇴",name:"Bolívia",dial:"+591"),.init(flag:"🇨🇦",name:"Canadá",dial:"+1"),
        .init(flag:"🇨🇱",name:"Chile",dial:"+56"),.init(flag:"🇨🇳",name:"China",dial:"+86"),
        .init(flag:"🇨🇴",name:"Colômbia",dial:"+57"),.init(flag:"🇪🇸",name:"Espanha",dial:"+34"),
        .init(flag:"🇺🇸",name:"Estados Unidos",dial:"+1"),.init(flag:"🇫🇷",name:"França",dial:"+33"),
        .init(flag:"🇮🇳",name:"Índia",dial:"+91"),.init(flag:"🇮🇹",name:"Itália",dial:"+39"),
        .init(flag:"🇯🇵",name:"Japão",dial:"+81"),.init(flag:"🇲🇽",name:"México",dial:"+52"),
        .init(flag:"🇵🇾",name:"Paraguai",dial:"+595"),.init(flag:"🇵🇪",name:"Peru",dial:"+51"),
        .init(flag:"🇵🇹",name:"Portugal",dial:"+351"),.init(flag:"🇬🇧",name:"Reino Unido",dial:"+44"),
        .init(flag:"🇺🇾",name:"Uruguai",dial:"+598"),.init(flag:"🇻🇪",name:"Venezuela",dial:"+58"),
        .init(flag:"🌐",name:"Outro código internacional",dial:"+")
    ].sorted{$0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending}
}
private struct PixelCountryPicker:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var pixelGreen
    @Binding var selected:PixelContactCountry
    @State private var query=""
    private var rows:[PixelContactCountry] {
        PixelContactCountry.all.filter{query.isEmpty || $0.name.localizedStandardContains(query) || $0.dial.contains(query)}
    }
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:"Selecionar país",left:.close,action:{dismiss()}){EmptyView()}.padding(.top,15)
            PixelSearchField(text:$query,placeholder:"País ou código",glass:true).padding(.horizontal,16)
            ScrollView{
                AccountCard(sheet:true){
                    ForEach(rows){country in
                        Button{selected=country;dismiss()}label:{
                            HStack(spacing:12){
                                Text(country.flag).font(.title2)
                                Text(country.name).font(.body)
                                Spacer(minLength:4)
                                Text(country.dial).foregroundStyle(pixelMuted)
                                if selected==country{AccountGlyph(icon:.check,color:pixelGreen,size:18)}
                            }.padding(.horizontal,16).padding(.vertical,7).frame(minHeight:48).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if country.id != rows.last?.id{AccountDivider(leading:55)}
                    }
                }.padding(16)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground.ignoresSafeArea()).presentationDetents([.large]).presentationDragIndicator(.hidden)
    }
}

