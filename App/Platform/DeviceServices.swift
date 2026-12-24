import AVFoundation
import Network
import Speech
import SwiftUI
import UserNotifications
import Vision

enum Connectivity {
    static func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "TradeMemory.connectivity"))
        }
    }
}

enum PhotoSanitizer {
    /// Redraws the picture so location and camera details in the original file are not kept.
    static func clean(_ data: Data, maximumSide: CGFloat = 2_000) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maximumSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

enum PlateTextReader {
    /// Reads label text on the device. Language correction is off because it "fixes" model numbers.
    static func lines(in imageData: Data) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        return try await request.perform(on: imageData, orientation: nil).compactMap { $0.topCandidates(1).first?.string }
    }
}

@MainActor
@Observable
final class VoiceRecorder {
    enum Problem { case permissionDenied, recordingFailed }

    private(set) var isRecording = false
    private(set) var startedAt: Date?
    private(set) var problem: Problem?
    private var recorder: AVAudioRecorder?

    func start() async {
        problem = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = .permissionDenied
            return
        }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .spokenAudio)
            try audio.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1,
            ])
            guard recorder.record() else {
                problem = .recordingFailed
                return
            }
            self.recorder = recorder
            startedAt = Date()
            isRecording = true
        } catch {
            problem = .recordingFailed
        }
    }

    func stop() -> URL? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return recorder.url
    }
}

enum VoiceTranscriber {
    /// Nil when this phone cannot transcribe without a network. The recording is kept either way,
    /// and audio is never sent to a server for transcription.
    static func transcribe(_ url: URL, locale: Locale = .current) async -> String? {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized, let recognizer = SFSpeechRecognizer(locale: locale),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { return nil }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let once = ResumeOnce(continuation)
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    once.resume(result.bestTranscription.formattedString)
                } else if error != nil {
                    once.resume(nil)
                }
            }
        }
    }

    /// The recognizer may report an error after a final result. A continuation must resume only once.
    private final class ResumeOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<String?, Never>?
        init(_ continuation: CheckedContinuation<String?, Never>) { self.continuation = continuation }
        func resume(_ text: String?) {
            let pending = lock.withLock {
                defer { continuation = nil }
                return continuation
            }
            pending?.resume(returning: text)
        }
    }
}

enum FollowUpReminder {
    /// Asks the technician to report back after a job. The text names no customer, model or card.
    static func schedule(for cardID: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "How did the repair go?")
        content.body = String(localized: "A quick field report helps the next technician.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "follow-up-\(cardID)", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 24 * 60 * 60, repeats: false))
        return (try? await center.add(request)) != nil
    }

    static func cancel(for cardID: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["follow-up-\(cardID)"])
    }
}
