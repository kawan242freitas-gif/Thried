import SwiftUI
import UIKit
import UserNotifications

// This row reports the real iOS permission. Reading the settings on entry
// never prompts; only a deliberate tap may request authorization or open
// the application's Settings. No notification requests or push registrations
// are created in this local build.
struct PixelNotificationPermissionRow:View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var status:UNAuthorizationStatus?
    @State private var busy=false
    @State private var errorMessage:String?
    @State private var showError=false

    private var statusText:String {
        guard let status else{return "Verificando…"}
        switch status {
        case .notDetermined:return "Não solicitada"
        case .denied:return "Negada"
        case .authorized:return "Permitida"
        case .provisional:return "Provisória"
        case .ephemeral:return "Temporária"
        @unknown default:return "Indisponível"
        }
    }
    private var actionHint:String {
        switch status {
        case .notDetermined?,.provisional?:return "Solicitar autorização ao iPhone."
        case nil:return "Aguardando a verificação da permissão."
        default:return "Abrir os Ajustes do iPhone para alterar a permissão."
        }
    }
    var body:some View {
        Button(action:activate) {
            AccountRow(title:"Permissão no iPhone",icon:.bell,value:statusText)
        }.buttonStyle(.plain)
            .disabled(busy || status==nil)
            .accessibilityHint(actionHint)
            .task{await refresh()}
            .onChange(of:scenePhase){_,phase in
                if phase == .active {Task{await refresh()}}
            }
            .alert("Permissão de notificações",isPresented:$showError) {
                Button("OK",role:.cancel){}
            }message:{
                Text(errorMessage ?? "Não foi possível consultar ou alterar a permissão.")
            }
    }
    @MainActor private func refresh() async {
        let settings=await UNUserNotificationCenter.current().notificationSettings()
        status=settings.authorizationStatus
    }
    @MainActor private func activate() {
        guard !busy,let status else{return}
        if status == .notDetermined || status == .provisional {
            busy=true
            Task { @MainActor in
                defer{busy=false}
                do {
                    _ = try await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound,.badge])
                }catch{
                    errorMessage="Não foi possível solicitar a permissão. Você pode conferir os Ajustes do iPhone."
                    showError=true
                }
                await refresh()
            }
        }else{
            guard let url=URL(string:UIApplication.openSettingsURLString)else{return}
            UIApplication.shared.open(url,options:[:]) { opened in
                if !opened {
                    Task { @MainActor in
                        errorMessage="Abra Ajustes do iPhone, selecione Pixel e confira as permissões de notificações."
                        showError=true
                    }
                }
            }
        }
    }
}
