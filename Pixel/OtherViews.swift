import SwiftUI

struct EditProfileView: View {
    @Environment(\.pixelAccent) private var accent
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @AppStorage("pixel.profile.mood.emoji") private var emoji="😁"
    @AppStorage("pixel.profile.mood.expiry") private var expiry:Double=0
    @State private var photo=false
    @State private var nameSheet=false
    @State private var recado=false
    @State private var phone=false
    var body:some View{
        AccountPage("Perfil",keepTab:true,right:{EmptyView()}){
            VStack(spacing:28){
                Button{photo=true}label:{
                    VStack(spacing:13){
                        Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:120,photoJPEG:model.profile.photoJPEG)
                        Text("Editar foto").font(.system(size:17,weight:.medium)).foregroundStyle(accent)
                    }.frame(maxWidth:.infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Editar foto do perfil")
                AccountCard{
                    Button{nameSheet=true}label:{
                        profileRow("Nome",value:model.profile.name)
                    }.buttonStyle(.plain)
                    AccountDivider()
                    Button{recado=true}label:{
                        PixelDeadlineView(deadline:expiry>0 ? Date(timeIntervalSince1970:expiry):nil){now in
                            profileRow("Recado",value:model.profile.bio.isEmpty || (expiry>0 && expiry<=now.timeIntervalSince1970) ? "Adicionar recado":emoji+" "+model.profile.bio,valueColor:accent)
                        }
                    }.buttonStyle(.plain)
                    AccountDivider()
                    NavigationLink{ProfileUsernameView()}label:{
                        profileRow("Nome de usuário",value:model.profile.handle.isEmpty ? "Adicionar nome de usuário":"@"+model.profile.handle)
                    }.buttonStyle(.plain)
                    AccountDivider()
                    Button{phone=true}label:{
                        profileRow("Número de telefone",value:model.profile.phone ?? "Adicionar número")
                    }.buttonStyle(.plain)
                    AccountDivider()
                    NavigationLink{ProfileLinksView()}label:{
                        profileRow("Links",value:(model.profile.links ?? []).isEmpty ? "Adicionar links":(model.profile.links ?? []).joined(separator:" · "),valueColor:accent)
                    }.buttonStyle(.plain)
                }
            }.padding(.top,24).padding(.bottom,18)
        }
        .onAppear{migrateProfileRecado(model)}
        .pixelBottomSheet(isPresented:$photo){ProfilePhotoOptions()}
        .sheet(isPresented:$nameSheet){ProfileNameSheet()}
        .sheet(isPresented:$recado){AccountMoodSheet()}
        .sheet(isPresented:$phone){ProfilePhoneChangeSheet()}
    }

    private func profileRow(_ title:String,value:String,valueColor:Color = pixelMuted)->some View{
        HStack(alignment:.center,spacing:10){
            ViewThatFits(in:.horizontal){
                HStack(spacing:8){
                    Text(title).font(.body).foregroundStyle(pixelInk).lineLimit(1).fixedSize(horizontal:true,vertical:false)
                    Spacer(minLength:6)
                    Text(value).font(.body).foregroundStyle(valueColor).lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.7)
                }
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(.body).foregroundStyle(pixelInk)
                    Text(value).font(.subheadline).foregroundStyle(valueColor).lineLimit(2)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            AccountGlyph(icon:.chevron,color:pixelMuted,size:16)
        }.padding(.horizontal,20).padding(.vertical,10).frame(minHeight:51).contentShape(Rectangle())
    }
}
