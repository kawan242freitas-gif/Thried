import SwiftUI
import AVFoundation
import AudioToolbox
import UIKit
import Combine

/// Records only after an explicit tap. The temporary audio is never uploaded:
/// the caller receives an AAC/M4A copy only when the user taps Salvar.
struct PixelVoiceRecorderSheet: View {
    var onSave: (Data, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixelAccent) private var accent

    private enum Permission: Equatable { case checking, granted, denied }
    private enum Phase: Equatable { case idle, recording, ready }
    @State private var permission: Permission = .checking
    @State private var phase: Phase = .idle
    @State private var recorder: AVAudioRecorder?
    @State private var player: AVAudioPlayer?
    @State private var tempURL: URL?
    @State private var sessionActivated = false
    @State private var visible = false
    @State private var elapsed: TimeInterval = 0
    @State private var duration: TimeInterval = 0
    @State private var playhead: TimeInterval = 0
    @State private var playing = false
    @State private var problem: String?
    @State private var replaceConfirm = false

    private let maximumSeconds: TimeInterval = 120
    private let maximumBytes = 1_250_000
    private var clockActive:Bool{visible && scenePhase == .active && (phase == .recording || playing)}

    var body: some View {
        VStack(spacing: 0) {
            AccountHeader(title: "Mensagem de voz", left: .close, leftLabel: "Cancelar", action: { close() }) {
                EmptyView()
            }.padding(.top, 14)
            ScrollView {
                VStack(spacing: 24) {
                    if permission == .checking {
                        ProgressView()
                            .padding(.top, 30)
                        Text("Verificando acesso ao microfone…").foregroundStyle(pixelMuted)
                    } else if permission == .denied {
                        permissionDenied
                    } else {
                        recordingContent
                    }
                }.padding(20)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(accountSheetBackground)
        .presentationDetents([.medium, .large]).pixelBottomSheetLayout([.medium, .large], grabber: false)
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
        .onAppear {
            visible = true
            checkPermission()
        }
        .onDisappear {
            visible = false
            clearDraft()
        }
        .onChange(of: scenePhase) { _, value in
            if value == .background {
                // Never carry microphone capture into the background.
                clearDraft()
            } else if value == .active {
                checkPermission(requestIfNeeded: false)
            }
        }
        .task(id:clockActive){
            while !Task.isCancelled && clockActive{
                do{try await Task.sleep(for:.milliseconds(150),tolerance:.milliseconds(20))}catch{return}
                guard !Task.isCancelled,clockActive else{return}
                tick()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            if phase == .recording { finishRecording() }
            if playing { pausePreview() }
        }
        .confirmationDialog("Descartar esta gravação?", isPresented: $replaceConfirm, titleVisibility: .visible) {
            Button("Gravar novamente", role: .destructive) { clearDraft() }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Não foi possível usar o microfone", isPresented: Binding(
            get: { problem != nil },
            set: { if !$0 { problem = nil } }
        )) {
            Button("OK") { problem = nil }
        } message: {
            Text(problem ?? "")
        }
    }

    private var permissionDenied: some View {
        VStack(spacing: 16) {
            Image(systemName: "mic.slash").font(.system(size: 40, weight: .light))
                .foregroundStyle(pixelMuted).padding(.top, 12)
            Text("Permita o acesso ao microfone").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Ative o microfone nos Ajustes do iPhone para gravar suas mensagens de voz. A gravação só começa quando você tocar em Iniciar gravação.")
                .foregroundStyle(pixelMuted).multilineTextAlignment(.center)
            AccountPrimaryButton(title: "Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Agora não") { close() }.foregroundStyle(accent).padding(8)
        }
    }

    private var recordingContent: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(accountSheetCard).frame(width: 82, height: 82)
                Image(systemName: phase == .ready ? "waveform" : "mic.fill")
                    .font(.system(size: 31, weight: .medium))
                    .foregroundStyle(phase == .recording ? .red : accent)
            }.accessibilityHidden(true)

            Text(timeText(phase == .recording ? elapsed : duration))
                .font(.system(size: 32, weight: .medium, design: .rounded).monospacedDigit())
                .accessibilityLabel("Duração " + timeText(phase == .recording ? elapsed : duration))

            if phase == .idle {
                Text("Até 2 minutos por mensagem.").font(.subheadline).foregroundStyle(pixelMuted)
                AccountPrimaryButton(title: "Iniciar gravação") { beginRecording() }
            } else if phase == .recording {
                Text("Gravando…").font(.subheadline).foregroundStyle(.red)
                ProgressView(value: min(1, elapsed / maximumSeconds)).tint(.red)
                    .accessibilityLabel("Gravação em andamento")
                Button { finishRecording() } label: {
                    Label("Parar gravação", systemImage: "stop.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(pixelInk)
                        .frame(maxWidth: .infinity).frame(minHeight: 46)
                        .background(.red, in: Capsule())
                }.buttonStyle(.plain)
            } else {
                HStack(spacing: 12) {
                    Button { togglePreview() } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 23))
                            .foregroundStyle(glyphTint)
                            .frame(width: 44, height: 44)
                            .pixelGlass(Circle(), interactive: true)
                    }.buttonStyle(.plain).accessibilityLabel(playing ? "Pausar prévia" : "Ouvir prévia")
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: duration > 0 ? min(1, playhead / duration) : 0).tint(accent)
                        Text(timeText(playhead) + " / " + timeText(duration))
                            .font(.caption).foregroundStyle(pixelMuted).monospacedDigit()
                    }
                }.padding(.horizontal, 6)
                AccountPrimaryButton(title: "Salvar mensagem de voz") { saveRecording() }
                Button("Gravar novamente") { replaceConfirm = true }
                    .foregroundStyle(accent).frame(minHeight: 44)
            }
            Text("O áudio fica salvo apenas neste dispositivo. Nenhuma mensagem é enviada pela internet.")
                .font(.footnote).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
        }
        .animation(nil, value: elapsed)
        .animation(nil, value: playhead)
    }

    private var glyphTint: Color { playing ? accent : .white }

    private func checkPermission(requestIfNeeded: Bool = true) {
        guard visible else { return }
        // This supported AVAudioSession API remains available on the iOS 17 deployment target.
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted: permission = .granted
        case .denied: permission = .denied; clearDraft()
        case .undetermined:
            permission = .checking
            guard requestIfNeeded else { return }
            AVAudioSession.sharedInstance().requestRecordPermission { allowed in
                DispatchQueue.main.async {
                    guard visible else { return }
                    permission = allowed ? .granted : .denied
                }
            }
        @unknown default: permission = .denied
        }
    }

    private func beginRecording() {
        guard visible, permission == .granted, phase == .idle else { return }
        let session = AVAudioSession.sharedInstance()
        guard session.isInputAvailable else {
            problem = "Nenhuma entrada de áudio disponível. Verifique as permissões e o microfone."
            return
        }
        clearDraft()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            sessionActivated = true
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("pixel-voice-\(UUID().uuidString).m4a")
            tempURL = url
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 24_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            recorder = newRecorder
            guard newRecorder.prepareToRecord(), newRecorder.record(forDuration: maximumSeconds) else {
                clearDraft()
                problem = "A gravação não pôde ser iniciada."
                return
            }
            elapsed = 0
            phase = .recording
        } catch {
            clearDraft()
            problem = "A entrada de áudio está indisponível. Tente novamente."
        }
    }

    private func finishRecording() {
        guard phase == .recording else { return }
        recorder?.stop()
        recorder = nil
        deactivateSession()
        guard let url = tempURL else { clearDraft(); return }
        do {
            let preview = try AVAudioPlayer(contentsOf: url)
            let actual = preview.duration
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard actual.isFinite, actual >= 0.25, actual <= maximumSeconds + 1, size > 0, size <= maximumBytes else {
                clearDraft()
                problem = "Gravação vazia, muito curta ou maior que o limite local. Tente novamente."
                return
            }
            duration = actual
            elapsed = actual
            playhead = 0
            player = preview
            phase = .ready
        } catch {
            clearDraft()
            problem = "Não foi possível preparar a prévia de áudio."
        }
    }

    private func togglePreview() {
        guard phase == .ready, let player else { return }
        if playing { pausePreview(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            sessionActivated = true
            if player.currentTime >= player.duration - 0.05 { player.currentTime = 0 }
            player.prepareToPlay()
            guard player.play() else {
                deactivateSession()
                problem = "A reprodução da prévia não pôde ser iniciada."
                return
            }
            playing = true
        } catch {
            deactivateSession()
            problem = "A saída de áudio está indisponível."
        }
    }

    private func pausePreview() {
        if let player {
            playhead = player.currentTime
            player.pause()
        }
        playing = false
        deactivateSession()
    }

    private func tick() {
        guard visible else { return }
        if phase == .recording, let recorder {
            if recorder.isRecording {
                elapsed = min(maximumSeconds, max(elapsed, recorder.currentTime))
                if elapsed >= maximumSeconds { finishRecording() }
            } else {
                finishRecording()
            }
        } else if phase == .ready, playing, let player {
            if player.isPlaying {
                playhead = player.currentTime
            } else {
                playing = false
                playhead = 0
                player.currentTime = 0
                deactivateSession()
            }
        }
    }

    private func saveRecording() {
        guard phase == .ready, let url = tempURL else { return }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= maximumBytes else {
                problem = "O arquivo ultrapassa o limite local."; return
            }
            let data = try Data(contentsOf: url)
            guard !data.isEmpty, data.count <= maximumBytes else {
                problem = "O arquivo está vazio ou ultrapassa o limite local."; return
            }
            let seconds = max(1, min(Int(maximumSeconds), Int(duration.rounded(.up))))
            clearDraft()
            onSave(data, seconds)
            dismiss()
        } catch {
            problem = "Não foi possível salvar a gravação local."
        }
    }

    private func deactivateSession() {
        guard sessionActivated else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        sessionActivated = false
    }

    private func clearDraft() {
        recorder?.stop()
        player?.stop()
        recorder = nil
        player = nil
        deactivateSession()
        if let url = tempURL { try? FileManager.default.removeItem(at: url) }
        tempURL = nil
        elapsed = 0; duration = 0; playhead = 0; playing = false
        phase = .idle
    }

    private func close() {
        clearDraft()
        dismiss()
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
