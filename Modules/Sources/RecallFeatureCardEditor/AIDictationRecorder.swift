import Foundation
import AVFoundation

/// Запись голоса для диктовки. Пишет m4a во временный файл, отдаёт данные для
/// транскрипции. iOS-специфика (AVAudioSession/разрешение) спрятана за #if, чтобы
/// модуль собирался и на macOS-хосте для тестов.
@MainActor
@Observable
public final class AIDictationRecorder {
    public enum Phase: Equatable { case idle, recording }

    public private(set) var phase: Phase = .idle
    public private(set) var elapsed: TimeInterval = 0

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var timer: Timer?
    private var startDate: Date?
    private var maxDuration: TimeInterval = 300
    private var onAutoStop: (() -> Void)?

    public init() {}

    public func requestPermission() async -> Bool {
        #if os(iOS)
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { granted in cont.resume(returning: granted) }
        }
        #else
        return false
        #endif
    }

    /// Начинает запись (m4a/AAC). `onAutoStop` дёргается, если достигнут лимит длительности.
    public func start(maxDuration: TimeInterval, onAutoStop: @escaping () -> Void) throws {
        self.maxDuration = maxDuration
        self.onAutoStop = onAutoStop
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recall-dictation-\(UUID().uuidString)").appendingPathExtension("m4a")
        fileURL = url

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default)
        try session.setActive(true)
        #endif

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        let rec = try AVAudioRecorder(url: url, settings: settings)
        rec.record()
        recorder = rec
        phase = .recording
        startDate = .now
        elapsed = 0
        startTimer()
    }

    /// Останавливает запись и возвращает аудио для транскрипции.
    @discardableResult
    public func stop() -> (data: Data, format: String, duration: TimeInterval)? {
        // Длительность — от даты старта, а не от тиков таймера: тики могли отставать.
        let duration = startDate.map { Date.now.timeIntervalSince($0) } ?? elapsed
        timer?.invalidate(); timer = nil
        startDate = nil
        recorder?.stop()
        recorder = nil
        phase = .idle
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        return (data, "m4a", duration)
    }

    public func cancel() {
        timer?.invalidate(); timer = nil
        startDate = nil
        recorder?.stop()
        recorder = nil
        phase = .idle
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private func startTimer() {
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        // .common: в default-режиме таймер замирает во время скролла,
        // замораживая счётчик и откладывая авто-стоп.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard phase == .recording, let startDate else { return }
        // Считаем от даты старта — пропущенные тики не искажают время.
        elapsed = Date.now.timeIntervalSince(startDate)
        if elapsed >= maxDuration {
            onAutoStop?()
        }
    }
}
