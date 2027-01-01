import SwiftUI

/// Voice-search card: caller supplies playback state. User recordings play locally;
/// fictional sample rows retain an explicitly labeled silent visualization.
struct SearchVoiceCard: View {
    let message: Message
    let conversation: Conversation
    let isPlaying: Bool
    let progress: Double
    var onToggle: () -> Void
    var onScrub: (Double) -> Void

    @EnvironmentObject private var model: PixelStore
    @AppStorage("pixel.demo.avatar") private var avatarIndex = 0

    private let cardColor = receivedColor
    private let idleWave = pixelAdaptiveColor(dark:0x5C5C5C,light:0xA6A6A6)
    private let playedWave = pixelAdaptiveColor(dark:0xB8B8B8,light:0x555555)
    private let glyphColor = pixelAdaptiveColor(dark:0xADADAD,light:0x606060)
    private var marker: Color { message.mine ? pixelInk : Color(red: 0.29, green: 0.64, blue: 0.99) }

    private var normalizedProgress: Double { min(1, max(0, progress.isFinite ? progress : 0)) }
    private var duration: Int { max(0, message.duration ?? 0) }
    private var timeText: String {
        let value = (normalizedProgress > 0 || isPlaying) ? Int(Double(duration) * normalizedProgress) : duration
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    @State private var samples:[CGFloat]=[]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            senderAvatar
            Button(action: onToggle) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(glyphColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pausar mensagem de voz" : "Reproduzir mensagem de voz")
            .accessibilityHint(message.recordedAudio != nil ? "Reproduz a gravação salva neste dispositivo" : "Simulação local sem áudio")

            VStack(alignment: .leading, spacing: 0) {
                waveform
                HStack(spacing: 7) {
                    Text(timeText)
                        .font(.caption)
                        .monospacedDigit()
                        .accessibilityHidden(true)
                    if message.recordedAudio == nil {
                        Text("Prévia sem áudio")
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .foregroundStyle(glyphColor)
                .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 76)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .task(id:message.id){
            samples=await PixelVoiceWaveSamples.samples(for:message.id,audio:message.recordedAudio)
        }
    }

    private var senderAvatar: some View {
        Avatar(
            initials: message.mine ? pixelProfileInitials(model.profile.name) : conversation.initials,
            color: message.mine ? max(0, avatarIndex) % 5 : conversation.color,
            size: 45,
            photoJPEG: message.mine ? model.profile.photoJPEG : conversation.groupPreferences?.photoJPEG
        )
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "mic.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(marker)
                .frame(width: 19, height: 19)
                .background(cardColor, in: Circle())
                .offset(x: 3, y: 2)
        }
        .accessibilityHidden(true)
    }

    private var waveform: some View {
        GeometryReader { geo in
            let usableWidth=max(1,geo.size.width-2*PixelVoiceTrackMetrics.inset)
            let values=samples.isEmpty ? (PixelVoiceWaveSamples.cached(message.id) ?? PixelVoiceWaveSamples.fallback(message.id)):samples
            PixelVoiceTrackDrawing(progress:normalizedProgress,values:values,scale:1,
                ink:playedWave,unplayed:idleWave,marker:marker)
                .animation(reduceMotion ? nil:.linear(duration:0.08),value:normalizedProgress)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 6)
                .onChanged { drag in
                    guard abs(drag.translation.width) >= abs(drag.translation.height) else { return }
                    scrub(to: drag.location.x, width: usableWidth)
                })
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                scrub(to: tap.location.x, width: usableWidth)
            })
        }
        .frame(height: 44)
        .accessibilityLabel("Posição da mensagem de voz")
        .accessibilityValue("\(timeText) de \(String(format: "%d:%02d", duration / 60, duration % 60))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onScrub(min(1, normalizedProgress + 0.1))
            case .decrement: onScrub(max(0, normalizedProgress - 0.1))
            @unknown default: break
            }
        }
    }

    private func scrub(to x: CGFloat, width: CGFloat) {
        onScrub(min(1, max(0, Double((x-PixelVoiceTrackMetrics.inset)/width))))
    }
}
