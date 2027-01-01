import SwiftUI
import AVFoundation
import AudioToolbox
import UIKit
import Combine
import QuartzCore

// Pure meter state. The display clock only controls position. All heights
// above the baseline come from AVAudioRecorder, including during a hold.
struct PixelVoiceMeterTrace {
    static let barsPerSecond = 15.0
    static let capacity = 256
    static let floorLevel: CGFloat = 0.05
    private(set) var bars: [CGFloat] = []
    private(set) var preview: [CGFloat] = []
    private(set) var fraction: CGFloat = 0
    private var lastSlot = -1

    mutating func read(power: Float, seconds: Double) {
        guard seconds.isFinite, seconds >= 0, seconds <= 121, power.isFinite else { return }
        let position = seconds * Self.barsPerSecond
        let slot = Int(position)
        guard slot >= lastSlot else { return }
        let value = max(Self.floorLevel, CGFloat(pow(10, Double(max(-65, min(0, power))) / 35)))
        if slot > lastSlot {
            // After a stall, skip stale time immediately. Never replay a backlog.
            let added = min(Self.capacity, slot - lastSlot)
            if bars.count + added > Self.capacity {
                bars.removeFirst(bars.count + added - Self.capacity)
            }
            bars.append(contentsOf: repeatElement(Self.floorLevel, count: added))
            lastSlot = slot
        }
        fraction = CGFloat(position - Double(slot))
        bars[bars.count - 1] = max(bars[bars.count - 1], value)
        // A separate time base keeps the whole draft within the 1,500-value
        // budget even at 120 seconds, independently of screen refresh rate.
        let bucket = Int(seconds * 10)
        if preview.count <= bucket {
            preview.append(contentsOf: repeatElement(Self.floorLevel, count: bucket + 1 - preview.count))
        }
        preview[bucket] = max(preview[bucket], value)
    }
}

@MainActor private final class PixelVoiceFrameTarget: NSObject {
    weak var meter: PixelVoiceLiveMeter?
    @objc func step(_ link: CADisplayLink) {
        guard let meter else { link.invalidate(); return }
        meter.step(link)
    }
}

@MainActor final class PixelVoiceLiveMeter: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private(set) var trace = PixelVoiceMeterTrace()
    private var checkpoint = PixelVoiceMeterTrace()
    private weak var source: AVAudioRecorder?
    private var link: CADisplayLink?
    private var started: CFTimeInterval = 0
    private var offset: TimeInterval = 0

    func start(_ recorder: AVAudioRecorder, offset: TimeInterval) {
        stop()
        checkpoint = trace
        self.offset = offset
        source = recorder
        started = CACurrentMediaTime()
        let target = PixelVoiceFrameTarget()
        target.meter = self
        let driver = CADisplayLink(target: target, selector: #selector(PixelVoiceFrameTarget.step(_:)))
        driver.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link = driver
        driver.add(to: .main, forMode: .common)
    }

    fileprivate func step(_ driver: CADisplayLink) {
        guard driver === link, let source, source.isRecording else { return }
        let now = CACurrentMediaTime()
        source.updateMeters()
        let power = source.averagePower(forChannel: 0)
        objectWillChange.send()
        trace.read(power: power, seconds: offset + max(0, now - started))
    }

    func stop() {
        link?.invalidate()
        link = nil
        source = nil
    }

    func rollback() {
        stop()
        trace = checkpoint
    }

    func reset() {
        stop()
        trace = PixelVoiceMeterTrace()
        checkpoint = PixelVoiceMeterTrace()
    }
}

// Only the live Canvas observes frame changes. The surrounding ChatView
// continues to receive phase, duration and preview changes at low frequency.
private struct PixelVoiceLiveCanvas: View {
    @ObservedObject var meter: PixelVoiceLiveMeter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let bars = meter.trace.bars
        let fraction = reduceMotion ? CGFloat.zero : meter.trace.fraction
        Canvas { context, size in
            let count = max(1, Int(size.width / 4))
            let pitch = size.width / CGFloat(count)
            for index in 0..<min(count, bars.count) {
                let value = bars[bars.count - index - 1]
                let height = max(2, min(size.height - 4, value * 28))
                let x = CGFloat(count - index - 1) * pitch - fraction * pitch
                let rect = CGRect(x: x, y: (size.height - height) / 2, width: 2, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(pixelInk.opacity(0.65)))
            }
        }
        .clipped()
        .transaction { $0.animation = nil }
    }
}


/// Inline voice notes are private local drafts. A held recording is saved only
/// on an explicit release or Send; a locked recording needs an explicit Send.
@MainActor final class PixelInlineVoiceRecorder: ObservableObject {
    enum Phase: Equatable { case idle, held, locked, paused, preparing }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var levels: [CGFloat] = []
    @Published private(set) var dragOffset: CGSize = .zero
    @Published private(set) var playing = false
    @Published private(set) var playhead: TimeInterval = 0
    @Published private(set) var holdHint = false
    @Published var problem: String?
    @Published private(set) var permissionDenied = false

    private struct Segment {
        let url: URL
        let duration: TimeInterval
        let byteCount: Int
    }
    private let maximumSeconds: TimeInterval = 120
    private let maximumBytes = 1_250_000
    private let maximumSegments = 48
    private let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
        AVSampleRateKey: 24_000,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 32_000,
        AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
    ]
    private var segments: [Segment] = []
    private var directory: URL?
    private var recorder: AVAudioRecorder?
    private var recorderURL: URL?
    let liveMeter = PixelVoiceLiveMeter()
    private var player: AVAudioPlayer?
    private var playerIndex = 0
    private var sessionActivated = false
    private var requestPending = false
    private var generation = UUID()
    private var exportSession: AVAssetExportSession?
    private var preparation: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var completedDuration: TimeInterval { segments.reduce(0) { $0 + $1.duration } }
    private var completedBytes: Int { segments.reduce(0) { $0 + $1.byteCount } }

    var isActive: Bool { phase != .idle }
    var showsPanel: Bool { phase == .locked || phase == .paused || phase == .preparing }
    var canResume: Bool {
        phase == .paused && maximumSeconds - completedDuration >= 0.25 && segments.count < maximumSegments && completedBytes < maximumBytes
    }

    func start(locked: Bool = false) {
        guard phase == .idle, !requestPending else { return }
        problem = nil
        permissionDenied = false
        holdHint = false; hintTask?.cancel()
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            guard startSegment() else { return }
            phase = locked ? .locked : .held
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .denied:
            permissionDenied = true
            problem = "Ative o microfone nos Ajustes do iPhone para gravar áudio."
        case .undetermined:
            // A system prompt can outlive the original finger press. Never
            // start capture in its completion handler; require a new gesture.
            let token = generation
            requestPending = true
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] allowed in
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    self.requestPending = false
                    self.permissionDenied = !allowed
                    if allowed { self.showHint() }
                    else { self.problem = "Ative o microfone nos Ajustes do iPhone para gravar áudio." }
                }
            }
        @unknown default:
            permissionDenied = true
            problem = "Acesso ao microfone indisponível."
        }
    }

    func showHint() {
        guard phase == .idle else { return }
        holdHint = true
        hintTask?.cancel()
        hintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.holdHint = false
        }
    }

    /// Resolve intentional dominant movement, never use an end event to send
    /// after a locked/cancelled gesture. Use window coordinates so expansion
    /// of the measured footer cannot move the gesture's origin.
    func move(_ translation: CGSize) {
        guard phase == .held else { return }
        dragOffset = CGSize(width: min(0, max(-100, translation.width)), height: min(0, max(-90, translation.height)))
        let left = max(0, -translation.width), up = max(0, -translation.height)
        if left >= 88 && left >= up * 0.95 {
            cancel()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else if up >= PixelVoiceLockGeometry.threshold && up > left {
            dragOffset = .zero
            phase = .locked
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    func release(_ translation: CGSize, cancelled: Bool, onSave: @escaping (Data, Int) -> Void) {
        guard phase == .held else { return }
        if cancelled { cancel(); return }
        move(translation)
        guard phase == .held else { return }
        send(onSave: onSave)
    }

    func pause() {
        guard phase == .locked || phase == .held else { return }
        let finished = finishSegment()
        guard !segments.isEmpty, completedDuration >= 0.25 else {
            cancel()
            problem = "Gravação muito curta ou indisponível. Tente novamente."
            return
        }
        phase = .paused
        playhead = 0; dragOffset = .zero
        if !finished { problem = "A última parte não pôde ser gravada. As partes anteriores foram mantidas." }
    }

    func resume() {
        guard canResume else { return }
        stopPreview(reset: true)
        guard startSegment() else { return }
        phase = .locked
    }

    func interrupt(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        if phase == .held || phase == .locked { pause() }
        else if phase == .paused { stopPreview(reset: false) }
        // No automatic resumption or sending after an interruption.
    }

    func tick() {
        if phase == .held || phase == .locked, let recorder {
            let current = min(maximumSeconds, completedDuration + max(0, recorder.currentTime))
            if current.isFinite, current.rounded(.down) != elapsed.rounded(.down) { elapsed = current }
            let currentBytes = recorderURL.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
            if !recorder.isRecording || current >= maximumSeconds || completedBytes + currentBytes >= maximumBytes {
                // A limit creates a reviewable draft, not an automatic send.
                pause()
            }
        } else if phase == .paused, playing, let player {
            if player.isPlaying {
                playhead = min(elapsed, segmentOffset(before: playerIndex) + player.currentTime)
            } else if playerIndex + 1 < segments.count {
                if !playSegment(playerIndex + 1, from: 0) { stopPreview(reset: false) }
            } else {
                stopPreview(reset: true)
            }
        }
    }

    func togglePreview() {
        guard phase == .paused, !segments.isEmpty else { return }
        if playing { stopPreview(reset: false); return }
        if playhead >= elapsed - 0.05 { playhead = 0 }
        do {
            try activateSession(recording: false)
            let position = locate(playhead)
            guard playSegment(position.index, from: position.offset) else {
                stopPreview(reset: false)
                problem = "Não foi possível reproduzir a prévia."
                return
            }
        } catch {
            stopPreview(reset: false)
            problem = "A saída de áudio está indisponível."
        }
    }

    func seek(fraction: Double) {
        guard phase == .paused, elapsed > 0 else { return }
        let wasPlaying = playing
        stopPreview(reset: false)
        playhead = min(elapsed, max(0, fraction * elapsed))
        if wasPlaying && playhead < elapsed - 0.04 { togglePreview() }
    }

    /// Finalize every segment into a closed M4A before local storage;
    /// a pause never depends on playing an incompletely-written AAC file.
    func send(onSave: @escaping (Data, Int) -> Void) {
        guard phase == .held || phase == .locked || phase == .paused else { return }
        if phase != .paused, !finishSegment() {
            if segments.isEmpty { cancel(); problem = "Não foi possível finalizar a gravação." }
            else {
                phase = .paused; dragOffset = .zero
                problem = "A última parte não pôde ser gravada. Ouça as partes anteriores antes de salvar."
            }
            return
        }
        stopPreview(reset: true)
        guard !segments.isEmpty, completedDuration >= 0.25,
              completedDuration <= maximumSeconds + 1, completedBytes <= maximumBytes else {
            cancel(); problem = "Gravação vazia, muito curta ou acima do limite."; return
        }
        let token = generation
        let snapshot = segments
        let duration = max(1, min(Int(maximumSeconds), Int(completedDuration.rounded(.up))))
        phase = .preparing
        if snapshot.count == 1 {
            do {
                let data = try boundedData(snapshot[0].url)
                cancel()
                onSave(data, duration)
            } catch {
                cancel(); problem = "Não foi possível preparar a mensagem de voz."
            }
            return
        }
        preparation = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let output = try await self.merge(snapshot, token: token)
                guard !Task.isCancelled, self.generation == token, self.phase == .preparing else { return }
                let data: Data
                do { data = try self.boundedData(output) }
                catch { try? FileManager.default.removeItem(at: output); throw error }
                self.cancel()
                onSave(data, duration)
            } catch {
                guard self.generation == token else { return }
                // A failed merge never saves a partial recording. Keep the
                // finished segments available for reviewing/retrying.
                self.exportSession = nil; self.preparation = nil
                self.phase = .paused
                self.problem = "Não foi possível juntar as partes da gravação. Ouça a prévia ou tente novamente."
            }
        }
    }

    func cancel() {
        generation = UUID()
        requestPending = false
        hintTask?.cancel(); hintTask = nil; holdHint = false
        preparation?.cancel(); preparation = nil
        exportSession?.cancelExport(); exportSession = nil
        liveMeter.reset()
        recorder?.stop(); recorder = nil; recorderURL = nil
        player?.stop(); player = nil
        deactivateSession()
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil; segments.removeAll(); levels.removeAll()
        elapsed = 0; playhead = 0; playing = false
        dragOffset = .zero; playerIndex = 0
        problem = nil; permissionDenied = false
        phase = .idle
    }

    private func startSegment() -> Bool {
        let remaining = maximumSeconds - completedDuration
        guard remaining >= 0.25, segments.count < maximumSegments, completedBytes < maximumBytes else { return false }
        let session = AVAudioSession.sharedInstance()
        guard session.recordPermission == .granted, session.isInputAvailable else {
            permissionDenied = session.recordPermission == .denied
            problem = "O microfone está indisponível. Verifique as permissões."
            return false
        }
        do {
            if directory == nil {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pixel-inline-voice-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                    attributes: [.protectionKey: FileProtectionType.complete])
                directory = folder
            }
            guard let directory else { throw VoiceError.invalid }
            try activateSession(recording: true)
            let url = directory.appendingPathComponent("\(UUID().uuidString).m4a")
            recorderURL = url
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            newRecorder.isMeteringEnabled = true
            recorder = newRecorder
            guard newRecorder.prepareToRecord(), newRecorder.record(forDuration: remaining) else { throw VoiceError.invalid }
            elapsed = completedDuration
            liveMeter.start(newRecorder, offset: elapsed)
            return true
        } catch {
            recorder?.stop(); recorder = nil
            if let recorderURL { try? FileManager.default.removeItem(at: recorderURL) }
            self.recorderURL = nil
            deactivateSession()
            if segments.isEmpty { cancel() }
            problem = "A gravação não pôde ser iniciada."
            return false
        }
    }

    /// Returns false on a damaged/oversized segment; the caller must then
    /// expose the retained previous draft instead of silently saving less.
    private func finishSegment() -> Bool {
        liveMeter.stop()
        guard let url = recorderURL else { return false }
        recorder?.stop(); recorder = nil; recorderURL = nil
        deactivateSession()
        var success = false
        defer { elapsed = min(maximumSeconds, completedDuration) }
        do {
            let audio = try AVAudioPlayer(contentsOf: url)
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard audio.duration.isFinite, audio.duration > 0,
                  completedDuration + audio.duration <= maximumSeconds + 1,
                  size > 0, completedBytes + size <= maximumBytes else { throw VoiceError.invalid }
            segments.append(Segment(url: url, duration: audio.duration, byteCount: size))
            levels = liveMeter.trace.preview
            success = true
        } catch {
            try? FileManager.default.removeItem(at: url)
            liveMeter.rollback()
        }
        return success
    }

    private func activateSession(recording: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if recording {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        } else {
            try session.setCategory(.playback, mode: .default)
        }
        try session.setActive(true)
        sessionActivated = true
    }

    private func deactivateSession() {
        guard sessionActivated else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        sessionActivated = false
    }

    private func segmentOffset(before index: Int) -> TimeInterval {
        segments.prefix(index).reduce(0) { $0 + $1.duration }
    }
    private func locate(_ seconds: TimeInterval) -> (index: Int, offset: TimeInterval) {
        var remaining = max(0, seconds)
        for (index, segment) in segments.enumerated() {
            if remaining < segment.duration || index == segments.count - 1 {
                return (index, min(max(0, segment.duration - 0.01), remaining))
            }
            remaining -= segment.duration
        }
        return (0, 0)
    }
    private func playSegment(_ index: Int, from offset: TimeInterval) -> Bool {
        guard segments.indices.contains(index) else { return false }
        do {
            let next = try AVAudioPlayer(contentsOf: segments[index].url)
            next.prepareToPlay()
            next.currentTime = min(max(0, next.duration - 0.01), max(0, offset))
            guard next.play() else { return false }
            player = next; playerIndex = index; playing = true
            playhead = min(elapsed, segmentOffset(before: index) + next.currentTime)
            return true
        } catch { return false }
    }
    private func stopPreview(reset: Bool) {
        if let player, !reset {
            playhead = min(elapsed, segmentOffset(before: playerIndex) + player.currentTime)
        }
        player?.stop(); player = nil; playing = false
        if reset { playhead = 0 }
        // The mic session belongs to recording until finishSegment.
        if recorder == nil { deactivateSession() }
    }

    private enum VoiceError: Error { case invalid }
    private func boundedData(_ url: URL) throws -> Data {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= maximumBytes else { throw VoiceError.invalid }
        let data = try Data(contentsOf: url)
        guard !data.isEmpty, data.count <= maximumBytes else { throw VoiceError.invalid }
        return data
    }

    private func merge(_ source: [Segment], token: UUID) async throws -> URL {
        guard let directory, generation == token else { throw VoiceError.invalid }
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw VoiceError.invalid }
        var cursor = CMTime.zero
        for segment in source {
            try Task.checkCancellation()
            guard generation == token else { throw VoiceError.invalid }
            let asset = AVURLAsset(url: segment.url)
            guard let incoming = try await asset.loadTracks(withMediaType: .audio).first else { throw VoiceError.invalid }
            let range = try await incoming.load(.timeRange)
            guard range.duration.isNumeric, range.duration.seconds > 0 else { throw VoiceError.invalid }
            try track.insertTimeRange(range, of: incoming, at: cursor)
            cursor = CMTimeAdd(cursor, range.duration)
        }
        try Task.checkCancellation()
        guard generation == token else { throw VoiceError.invalid }
        // Passthrough preserves the compact AAC mono voice settings. Some
        // compositions advertise M4A passthrough yet fail on final export;
        // retry the native M4A preset without ever exposing partial output.
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A] {
            try Task.checkCancellation()
            guard generation == token else { throw VoiceError.invalid }
            guard let exporter = AVAssetExportSession(asset: composition, presetName: preset),
                  exporter.supportedFileTypes.contains(.m4a) else { continue }
            exportSession = exporter
            let output = directory.appendingPathComponent("merged-\(UUID().uuidString).m4a")
            exporter.outputURL = output
            exporter.outputFileType = .m4a
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                exporter.exportAsynchronously { continuation.resume() }
            }
            do {
                try Task.checkCancellation()
                guard generation == token, exporter.status == .completed else { throw VoiceError.invalid }
                exportSession = nil
                let finalPlayer = try AVAudioPlayer(contentsOf: output)
                let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                // AAC padding after concatenation is allowed, but a truncated
                // merge must never masquerade as the completed voice note.
                let expected = source.reduce(0) { $0 + $1.duration }
                guard finalPlayer.duration.isFinite, finalPlayer.duration >= max(0.25, expected - 0.30),
                      finalPlayer.duration <= maximumSeconds + 1, size > 0, size <= maximumBytes else {
                    throw VoiceError.invalid
                }
                return output
            } catch {
                try? FileManager.default.removeItem(at: output)
                // Don't mutate a new draft's export session after cancellation.
                guard generation == token else { throw error }
                exportSession = nil
                try Task.checkCancellation()
                // Retry the next preset, if any.
            }
        }
        throw VoiceError.invalid
    }
}

/// A stable, clear UIKit overlay receives hold/move/end even when SwiftUI
/// swaps the visible composer. It is never placed inside the replaced branch.
struct PixelInlineVoicePressSurface: UIViewRepresentable {
    let enabled: Bool
    let onBegin: () -> Void
    let onMove: (CGSize) -> Void
    let onEnd: (CGSize, Bool) -> Void
    let onTap: () -> Void
    let onAccessibleStart: () -> Void

    final class TouchView: UIView {
        var accessibleStart: (() -> Void)?
        override func accessibilityActivate() -> Bool {
            guard let accessibleStart else { return false }
            accessibleStart(); return true
        }
    }

    final class Coordinator: NSObject {
        var parent: PixelInlineVoicePressSurface
        var origin: CGPoint = .zero
        var handling = false
        init(_ parent: PixelInlineVoicePressSurface) { self.parent = parent }
        @objc func hold(_ recognizer: UILongPressGestureRecognizer) {
            let point = recognizer.location(in: recognizer.view?.window)
            switch recognizer.state {
            case .began:
                guard parent.enabled else { return }
                origin = point; handling = true
                parent.onBegin()
            case .changed:
                guard handling else { return }
                parent.onMove(CGSize(width: point.x-origin.x, height: point.y-origin.y))
            case .ended, .cancelled, .failed:
                guard handling else { return }
                handling = false
                parent.onEnd(CGSize(width: point.x-origin.x, height: point.y-origin.y), recognizer.state != .ended)
            default: break
            }
        }
        @objc func tap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, parent.enabled else { return }
            parent.onTap()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.18
        hold.allowableMovement = 24
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        tap.require(toFail: hold)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(tap)
        return view
    }
    func updateUIView(_ uiView: TouchView, context: Context) {
        context.coordinator.parent = self
        // Don't disable the recognizer while a gesture is in progress: it
        // still owns the finger after the locked/composer transition.
        uiView.isUserInteractionEnabled = enabled || context.coordinator.handling
        uiView.isAccessibilityElement = enabled
        uiView.accessibilityTraits = .button
        uiView.accessibilityLabel = "Gravar mensagem de voz"
        uiView.accessibilityHint = "Pressione e segure; toque duas vezes com VoiceOver para gravar sem segurar."
        uiView.accessibleStart = enabled ? onAccessibleStart : nil
    }
}

// Dimensions in points relative to the stationary microphone centre.
// Movement is reversible until the existing gesture resolver commits.
struct PixelVoiceLockGeometry {
    let progress: CGFloat
    let height: CGFloat
    let width: CGFloat
    let top: CGFloat
    let arrowOpacity: Double
    let closed: Bool
    static let threshold: CGFloat = 74
    init(offset: CGSize, reduced: Bool) {
        let up = max(0, -offset.height)
        let p = min(1, up / Self.threshold)
        progress = p
        closed = p >= 0.32
        arrowOpacity = Double(min(1, max(0, (1-p)*1.65)))
        width = reduced ? 56 : 55 + 3*p
        height = reduced ? 82 : 166 - 82*p
        top = reduced ? -126 : -139 - 84*p
    }
}

// Return the controls separately. Keep the real TextField and touch surface
// mounted so the animation cannot reset a draft or create another recognizer.
struct PixelVoiceReturn: ViewModifier {
    let active: Bool
    let x: CGFloat
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content
            .offset(x: active && !reduced ? x : 0)
            .opacity(active ? 0 : 1)
            .animation(reduced ? nil : (active ? .easeOut(duration:0.10) :
                .timingCurve(0.18,0.8,0.28,1,duration:0.24).delay(delay)), value:active)
    }
}

struct PixelInlineVoiceHeldRow: View {
    @ObservedObject var recorder: PixelInlineVoiceRecorder
    let accent: Color
    let buttonInk: Color
    var microphoneSize: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var entered = false
    @State private var timerVisible = false
    @State private var lifted = false
    @State private var pulse = false

    var body: some View {
        let geometry = PixelVoiceLockGeometry(offset:recorder.dragOffset,reduced:reduced)
        HStack(spacing: 8) {
            Image(systemName: "mic.fill")
                .font(.system(size: 19))
                .foregroundStyle(timerVisible ? Color.red : pixelInk.opacity(0.62))
                .opacity(reduced || !pulse ? 1 : 0.22)
                .offset(x: entered || reduced ? 0 : 112)
                .accessibilityHidden(true)
            Text(pixelVoiceTime(recorder.elapsed)).monospacedDigit()
                .font(.system(size: 19)).foregroundStyle(pixelInk)
                .opacity(timerVisible || reduced ? 1 : 0)
                .accessibilityLabel("Duração " + pixelVoiceTime(recorder.elapsed))
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                Text("Deslize para cancelar").font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.65)
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .medium))
            }.foregroundStyle(pixelInk.opacity(0.68))
                .offset(x: reduced ? 0 : (entered ? recorder.dragOffset.width * 0.22 : 112))
            Spacer(minLength: 2)
            GroupMicrophoneGlyph().frame(width:21,height:23)
                .foregroundStyle(buttonInk)
                .frame(width: microphoneSize, height: microphoneSize)
                .background(accent.opacity(0.26 + 0.74 * Double(max(0,geometry.progress-0.72)/0.28)),in:Circle())
                .frame(minWidth:44,minHeight:44)
                .overlay {
                    lockGuide(geometry)
                }.accessibilityHidden(true)
        }
        .frame(height:44)
        .allowsHitTesting(false)
        .onChange(of:geometry.progress,initial:true) { _,p in
            // Do not hold back a quick swipe for the instructional animation.
            if p > 0.04 && !lifted { lifted=true }
        }
        .task(id:reduced) {
            if reduced { entered=true;timerVisible=true;lifted=true;pulse=false;return }
            withAnimation(.timingCurve(0.17,0.78,0.26,1,duration:0.34)){entered=true}
            do {
                try await Task.sleep(for:.milliseconds(700))
                withAnimation(.easeIn(duration:0.16)){timerVisible=true}
                withAnimation(.easeInOut(duration:0.48).repeatForever(autoreverses:true)){pulse=true}
                try await Task.sleep(for:.milliseconds(440))
                if !lifted { withAnimation(.timingCurve(0.18,0.76,0.23,1,duration:0.40)){lifted=true} }
            } catch { return }
        }
    }
    private func lockGuide(_ g:PixelVoiceLockGeometry) -> some View {
        let h:CGFloat = lifted ? g.height : 56
        return VStack(spacing:17) {
            Image(systemName:g.closed ? "lock" : "lock.open")
                .font(.system(size:21,weight:.medium)).frame(width:32,height:26)
            Image(systemName:"chevron.up").font(.system(size:17,weight:.semibold))
                .opacity(g.arrowOpacity)
        }
        .foregroundStyle(pixelInk.opacity(0.65))
        .padding(.top,18)
        .frame(width:g.width,height:h,alignment:.top)
        .background(.regularMaterial,in:Capsule())
        .clipShape(Capsule())
        .offset(y:lifted ? g.top+h/2 : 0)
        .opacity(lifted ? 1 : 0)
        .accessibilityHidden(true)
    }
}

struct PixelInlineVoicePanel: View {
    @ObservedObject var recorder: PixelInlineVoiceRecorder
    let accent: Color
    let buttonInk: Color
    let onSend: () -> Void
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                if recorder.phase == .paused {
                    Button { recorder.togglePreview() } label: {
                        Image(systemName: recorder.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(pixelInk)
                            .frame(width: 34, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(recorder.playing ? "Pausar prévia" : "Ouvir prévia")
                    previewWaveform
                    Text(pixelVoiceTime(recorder.playing ? recorder.playhead : recorder.elapsed))
                        .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(pixelInk)
                } else if recorder.phase == .preparing {
                    ProgressView().tint(pixelInk)
                    Text("Preparando áudio…").font(.system(size: 15, weight: .medium)).foregroundStyle(pixelInk)
                    Spacer(minLength: 0)
                } else {
                    Text(pixelVoiceTime(recorder.elapsed))
                        .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(pixelInk)
                        .accessibilityLabel("Duração " + pixelVoiceTime(recorder.elapsed))
                    PixelVoiceLiveCanvas(meter: recorder.liveMeter).frame(height: 34).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12).frame(height: 51).pixelGlass(Capsule())
            HStack {
                PixelRoundButton(icon: "trash", size: 40, glyph: 21, color: .red, label: "Descartar gravação") { recorder.cancel() }
                Spacer()
                if recorder.phase == .locked {
                    PixelRoundButton(icon: "pause.fill", size: 40, glyph: 19, color: pixelInk, label: "Pausar gravação") { recorder.pause() }
                } else if recorder.phase == .paused {
                    PixelRoundButton(icon: "mic", size: 40, glyph: 22, color: pixelInk, label: "Continuar gravação") { recorder.resume() }
                        .disabled(!recorder.canResume).opacity(recorder.canResume ? 1 : 0.45)
                } else { Color.clear.frame(width: 44, height: 44).accessibilityHidden(true) }
                Spacer()
                Button(action: onSend) {
                    Image(systemName: "paperplane.fill").font(.system(size: 20, weight: .semibold))
                        .rotationEffect(.degrees(45)).foregroundStyle(buttonInk)
                        .frame(width: 40, height: 40).background(accent, in: Circle())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Salvar mensagem de voz local")
                    .disabled(recorder.phase == .preparing)
                    .opacity(recorder.phase == .preparing ? 0.45 : 1)
            }
        }.frame(maxWidth: .infinity)
        .animation(nil, value: recorder.elapsed)
        .animation(nil, value: recorder.levels)
        .animation(nil, value: recorder.playhead)
    }

    @ViewBuilder private var previewWaveform: some View {
        let fraction = recorder.elapsed > 0 ? max(0, min(1, recorder.playhead / recorder.elapsed)) : 0
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Canvas { ctx, size in
                    let count = max(1, Int(size.width / 4))
                    let samples = recorder.levels
                    for index in 0..<count {
                        let position = Double(index) / Double(max(1, count - 1))
                        let source = min(max(0, samples.count - 1), Int(position * Double(max(0, samples.count - 1))))
                        let sample = samples.indices.contains(source) ? samples[source] : PixelVoiceMeterTrace.floorLevel
                        let height = max(2, min(size.height - 4, sample * 28))
                        let rect = CGRect(x: CGFloat(index)*size.width/CGFloat(count),
                                          y:(size.height-height)/2,width:2,height:height)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1),
                                 with: .color(position <= fraction ? accent : pixelInk.opacity(0.43)))
                    }
                }
                Circle().fill(accent).frame(width: 10, height: 10)
                    .offset(x: max(0, min(width-10, CGFloat(fraction)*(width-10))))
            }.frame(height: 34).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    recorder.seek(fraction: Double(max(0, min(width, value.location.x))/width))
                })
        }.frame(height: 34)
            .accessibilityLabel("Posição da prévia")
            .accessibilityValue(pixelVoiceTime(recorder.playhead) + " de " + pixelVoiceTime(recorder.elapsed))
            .accessibilityAdjustableAction { direction in
                guard recorder.elapsed > 0 else { return }
                switch direction {
                case .increment: recorder.seek(fraction: (recorder.playhead + 5) / recorder.elapsed)
                case .decrement: recorder.seek(fraction: (recorder.playhead - 5) / recorder.elapsed)
                @unknown default: break
                }
            }
    }
}

private func pixelVoiceTime(_ duration: TimeInterval) -> String {
    let seconds = max(0, Int(duration))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}
