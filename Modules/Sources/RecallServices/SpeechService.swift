import Foundation
#if canImport(AVFAudio)
import AVFAudio
#endif

/// Retains the system synthesizer for the full utterance and selects voices by
/// explicit BCP-47 language code so Serbian text is never spoken by a Russian
/// or English default voice.
@MainActor
public final class SpeechService {
    #if canImport(AVFAudio)
    private let synthesizer = AVSpeechSynthesizer()
    private var cachedVoices: [String: AVSpeechSynthesisVoice] = [:]
    private var unavailableLanguageCodes = Set<String>()
    #endif

    public init() {}

    public func isAvailable(languageCode: String) -> Bool {
        #if canImport(AVFAudio)
        return voice(for: languageCode) != nil
        #else
        return false
        #endif
    }

    public func speak(_ text: String, languageCode: String) {
        #if canImport(AVFAudio)
        guard let voice = voice(for: languageCode) else { return }
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        synthesizer.speak(utterance)
        #endif
    }

    public func stop() {
        #if canImport(AVFAudio)
        synthesizer.stopSpeaking(at: .immediate)
        #endif
    }

    #if canImport(AVFAudio)
    private func voice(for languageCode: String) -> AVSpeechSynthesisVoice? {
        if let cached = cachedVoices[languageCode] { return cached }
        if unavailableLanguageCodes.contains(languageCode) { return nil }

        let resolved: AVSpeechSynthesisVoice?
        if let exact = AVSpeechSynthesisVoice(language: languageCode) {
            resolved = exact
        } else {
            let base = languageCode.split(separator: "-").first.map(String.init)
            if let sameLanguage = AVSpeechSynthesisVoice.speechVoices().first(where: { voice in
                voice.language.split(separator: "-").first.map(String.init) == base
            }) {
                resolved = sameLanguage
            // Apple currently lists Croatian but not Serbian among built-in
            // VoiceOver languages. Serbian Latin text is highly phonemic and the
            // Croatian voice is a much closer pronunciation fallback than the
            // user's default Russian or English voice.
            } else if base == "sr" {
                resolved = AVSpeechSynthesisVoice(language: "hr-HR")
            } else {
                resolved = nil
            }
        }

        if let resolved {
            cachedVoices[languageCode] = resolved
        } else {
            unavailableLanguageCodes.insert(languageCode)
        }
        return resolved
    }
    #endif
}
