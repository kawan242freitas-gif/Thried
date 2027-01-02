import SwiftUI
import AVFoundation

// A bounded, local analysis of the actual recording, shared by the conversation
// and its read-only peek. UUIDs are immutable for saved recordings. No upload,
// microphone access, or persistent copy is needed to derive the waveform.
enum PixelVoiceWaveSamples {
    private static let cache = NSCache<NSString, NSArray>()
    static let count = 96

    static func cached(_ id:UUID)->[CGFloat]? {
        (cache.object(forKey:id.uuidString as NSString) as? [NSNumber])?.map{CGFloat($0.doubleValue)}
    }
    static func warmRecent(_ messages:[Message]) async {
        for message in messages.suffix(16) where message.kind=="voice" && message.recordedAudio != nil {
            guard !Task.isCancelled else{return}
            _ = await samples(for:message.id,audio:message.recordedAudio)
        }
    }
    static func samples(for id: UUID, audio: Data?) async -> [CGFloat] {
        let key = id.uuidString as NSString
        if let cached=cached(id){return cached}
        guard let audio, !audio.isEmpty, audio.count <= 2_500_000 else {
            return fallback(id)
        }
        let values = await Task.detached(priority: .utility) {
            decode(audio) ?? fallback(id)
        }.value
        cache.countLimit = 128
        cache.setObject(values.map { NSNumber(value: Double($0)) } as NSArray, forKey: key)
        return values
    }

    static func fallback(_ id: UUID) -> [CGFloat] {
        let bytes = Array(id.uuidString.utf8)
        return (0..<count).map { index in
            let value = (Int(bytes[index % bytes.count]) * 7 + index * 29 + Int(bytes[(index * 7 + 5) % bytes.count])) % 61
            return 0.16 + CGFloat(value) / 84
        }
    }

    private static func decode(_ data: Data) -> [CGFloat]? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try data.write(to: url, options: .atomic)
            let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
            let format = file.processingFormat
            let length = file.length
            // Imported recordings are limited to two minutes; reject malformed
            // files or extreme formats before allocating/iterating.
            guard length > 0, format.sampleRate > 0, format.sampleRate <= 96_000,
                  length <= AVAudioFramePosition(format.sampleRate * 125),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }
            var peaks = [Float](repeating: 0, count: count)
            var squares = [Double](repeating: 0, count: count)
            var sampleCounts = [Int](repeating: 0, count: count)
            var offset: AVAudioFramePosition = 0
            while offset < length {
                try file.read(into: buffer, frameCount: AVAudioFrameCount(min(4096, length - offset)))
                guard buffer.frameLength > 0, let channel = buffer.floatChannelData?[0] else { break }
                for i in 0..<Int(buffer.frameLength) {
                    let bucket = min(count - 1, Int((offset + AVAudioFramePosition(i)) * AVAudioFramePosition(count) / length))
                    let amplitude = abs(channel[i])
                    if amplitude.isFinite {
                        peaks[bucket] = max(peaks[bucket], amplitude)
                        let a=Double(amplitude)
                        squares[bucket] += a*a
                        sampleCounts[bucket] += 1
                    }
                }
                offset += AVAudioFramePosition(buffer.frameLength)
            }
            // Energy preserves the pauses and dynamics between syllables:
            // the old square-root-of-peak envelope made almost every bar tall.
            let envelope=(0..<count).map{index -> Double in
                guard sampleCounts[index]>0 else{return 0}
                let rms=sqrt(squares[index]/Double(sampleCounts[index]))
                return rms*0.88+Double(peaks[index])*0.12
            }
            let sorted=envelope.sorted()
            let reference=max(sorted[Int(Double(count-1)*0.94)],(sorted.last ?? 0)*0.35)
            guard reference>0.000_01 else{return Array(repeating:0,count:count)}
            return envelope.map{value in
                let normalized=min(1,max(0,(value/reference-0.035)/0.965))
                return CGFloat(pow(normalized,0.85))
            }
        } catch { return nil }
    }
}

/// Shared geometry keeps the actual bubble, peek and search identical at any scale.
enum PixelVoiceTrackMetrics {
    static let inset:CGFloat=6
    static let pitch:CGFloat=4.33
    static let barWidth:CGFloat=2.6
    static let maximumHeight:CGFloat=18.5
    static let markerDiameter:CGFloat=12

    static func value(_ values:[CGFloat],index:Int,bars:Int)->CGFloat{
        guard !values.isEmpty else{return 0}
        // Aggregate the source window rather than dropping samples between bars.
        let start=min(values.count-1,index*values.count/bars)
        let end=min(values.count,max(start+1,(index+1)*values.count/bars))
        let window=values[start..<end]
        let mean=sqrt(window.reduce(CGFloat.zero){$0+$1*$1}/CGFloat(window.count))
        return min(1,max(0,mean))
    }
}
struct PixelVoiceTrackDrawing: View, Animatable {
    var progress:Double
    let values:[CGFloat]
    let scale:CGFloat
    let ink:Color
    let unplayed:Color
    let marker:Color
    var animatableData:Double {
        get{progress}
        set{progress=newValue}
    }
    var body:some View{
        Canvas{context,size in
            let inset=PixelVoiceTrackMetrics.inset*scale
            let track=max(1,size.width-2*inset)
            let count=max(1,Int(track/(PixelVoiceTrackMetrics.pitch*scale)))
            let mid=size.height/2
            let step=track/CGFloat(count)
            let markerX=inset+CGFloat(min(1,max(0,progress)))*track
            for i in 0..<count{
                let x=inset+(CGFloat(i)+0.5)*step
                let value=PixelVoiceTrackMetrics.value(values,index:i,bars:count)
                let barWidth=min(PixelVoiceTrackMetrics.barWidth*scale,step)
                let height=max(barWidth,PixelVoiceTrackMetrics.maximumHeight*scale*value)
                let rect=CGRect(x:x-barWidth/2,y:mid-height/2,width:barWidth,height:height)
                context.fill(Path(roundedRect:rect,cornerRadius:barWidth/2),
                    with:.color(x<=markerX ? ink:unplayed))
            }
            let dot=PixelVoiceTrackMetrics.markerDiameter*scale
            context.fill(Path(ellipseIn:CGRect(x:markerX-dot/2,y:mid-dot/2,width:dot,height:dot)),
                with:.color(marker))
        }
    }
}

/// Same visual message content in both contexts; controls are read-only in the
/// contextual preview, and playback stays with the owning conversation.
struct PixelVoiceMessageContent<Stamp: View>: View {
    let message: Message
    let initials: String
    let avatarColor: Int
    let photo: Data?
    let ink: Color
    let secondary: Color
    let accent: Color
    let width: CGFloat
    var scale: CGFloat = 1
    var timeFont: CGFloat = 12
    var selected = false
    var playing = false
    var progress: Double = 0
    var elapsed: Int? = nil
    var speed: Float = 1
    var onPlay: (() -> Void)? = nil
    var onSpeed: (() -> Void)? = nil
    var onSeek: ((Double) -> Void)? = nil
    @ViewBuilder var stamp: () -> Stamp
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixelChatPassive) private var passive
    @State private var samples: [CGFloat] = []
    private var fraction: Double { min(1, max(0, progress.isFinite ? progress : 0)) }
    private var durationText: String { chatDuration(elapsed ?? message.duration) }
    private var speedText: String { speed == 1.5 ? "1,5x" : speed == 2 ? "2x" : "1x" }
    private var marker: Color { message.mine ? ink : accent }
    private var avatar: some View {
        Avatar(initials: initials, color: max(0, avatarColor), size: 43*scale, photoJPEG: photo)
            .overlay(alignment: message.mine ? .bottomTrailing : .bottomLeading) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13*scale))
                    .foregroundStyle(message.mine ? secondary : accent)
                    .offset(x: (message.mine ? 3 : -3)*scale, y: 1*scale)
            }.accessibilityHidden(true)
    }
    private var speedPill: some View {
        Text(speedText).font(.system(size: 12*scale, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: 41*scale, height: 23*scale)
            .background(.black.opacity(0.26), in: Capsule())
    }
    @ViewBuilder private var avatarOrSpeed: some View {
        if selected, let onSpeed {
            Button(action: onSpeed) {
                speedPill.frame(width: 43*scale, height: 43*scale).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel("Velocidade da reprodução")
                .accessibilityValue(speedText)
        } else { avatar }
    }

    @ViewBuilder private var playControl: some View {
        let glyph = Image(systemName: playing ? "pause.fill" : "play.fill")
            .font(.system(size: 20*scale))
            .foregroundStyle(ink)
            .frame(width: 39*scale, height: 44*scale)
            .contentShape(Rectangle())
        if let onPlay {
            Button(action: onPlay) { glyph }.buttonStyle(.plain)
                .accessibilityLabel(playing ? "Pausar mensagem de voz" : "Reproduzir mensagem de voz")
        } else { glyph }
    }

    private var waveform: some View {
        GeometryReader { geo in
            let inset = PixelVoiceTrackMetrics.inset*scale
            let track = max(1, geo.size.width-2*inset)
            let values = samples.isEmpty ? (PixelVoiceWaveSamples.cached(message.id) ?? PixelVoiceWaveSamples.fallback(message.id)) : samples
            let drawing = PixelVoiceTrackDrawing(progress:fraction,values:values,scale:scale,
                ink:ink,unplayed:secondary.opacity(0.66),marker:marker)
                .animation(reduceMotion ? nil : .linear(duration:0.08), value:fraction)
            if let onSeek {
                drawing.contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance:5).onChanged { drag in
                        guard abs(drag.translation.width) >= abs(drag.translation.height) else { return }
                        onSeek(min(1,max(0,Double((drag.location.x-inset)/track))))
                    })
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                        onSeek(min(1,max(0,Double((tap.location.x-inset)/track))))
                    })
                    .accessibilityLabel("Posição da mensagem de voz")
                    .accessibilityValue(durationText+" de "+chatDuration(message.duration))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: onSeek(min(1,fraction+0.1))
                        case .decrement: onSeek(max(0,fraction-0.1))
                        @unknown default: break
                        }
                    }
            } else { drawing.accessibilityHidden(true) }
        }.frame(height:44*scale)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:1*scale) {
            HStack(spacing:6*scale) {
                if message.mine { avatarOrSpeed }
                playControl
                waveform
                if !message.mine { avatarOrSpeed }
            }
            HStack(spacing:4*scale) {
                Text(durationText).font(.system(size:timeFont)).monospacedDigit()
                    .foregroundStyle(secondary)
                    .padding(.leading,(message.mine ? 94:45)*scale)
                Spacer(minLength:0)
                stamp()
            }
        }.frame(width:width)
            .task(id:message.id) {
                guard !passive else{return} // Cached waveform only, no temporary audio file.
                samples = await PixelVoiceWaveSamples.samples(for:message.id,audio:message.recordedAudio)
            }
    }
}
