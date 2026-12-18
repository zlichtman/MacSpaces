import AVFoundation

/// The agent's speaking voice (Settings → Tsukumo → Voice): Automatic (the best installed voice
/// for your language), one of this Mac's voices, or your own Personal Voice (macOS 14+, once
/// you allow it). Everything is spoken on this Mac. A saved id that names no installed voice
/// (one made from recordings by an older MacSpaces, say) speaks as Automatic.
enum WispVoices {
    static var chosenID: String? { UserDefaults.standard.string(forKey: WidgetOptions.Keys.wispVoice) }

    /// The chosen system voice if it's still installed, else Automatic.
    static func current() -> AVSpeechSynthesisVoice? {
        chosenID.flatMap(AVSpeechSynthesisVoice.init(identifier:)) ?? automatic()
    }

    static func automatic() -> AVSpeechSynthesisVoice? {
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        let matching = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
        return matching.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }

    static func isPersonal(_ voice: AVSpeechSynthesisVoice) -> Bool {
        if #available(macOS 14, *) { return voice.voiceTraits.contains(.isPersonalVoice) }
        return false
    }

    /// What the voice menus offer: Personal Voices, then just the two best Mac voices for your
    /// language (Premium or Enhanced only: the compact standard ones sound poor), a man's and a
    /// woman's where both exist, plus the voice already chosen for the agent so a saved pick keeps
    /// working. Novelty voices are left out.
    static func choices() -> [AVSpeechSynthesisVoice] {
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        let prefix = String(language.prefix(2))
        let all = AVSpeechSynthesisVoice.speechVoices()
        let personal = all.filter(isPersonal)
        let good = all.filter { voice in
            guard !isPersonal(voice), voice.language.hasPrefix(prefix), voice.quality != .default else { return false }
            if #available(macOS 14, *), voice.voiceTraits.contains(.isNoveltyVoice) { return false }
            return true
        }
        .sorted { a, b in
            if a.quality != b.quality { return a.quality.rawValue > b.quality.rawValue }
            let aLocal = a.language == language, bLocal = b.language == language
            if aLocal != bLocal { return aLocal }
            return a.name < b.name
        }
        var best: [AVSpeechSynthesisVoice] = []
        if let first = good.first {
            best.append(first)
            let other = good.first { $0.gender != first.gender && $0.gender != .unspecified } ?? good.dropFirst().first
            if let other { best.append(other) }
        }
        let saved = chosenID
        let kept = all.filter { voice in voice.identifier == saved && !best.contains(voice) && !personal.contains(voice) }
        return personal + best + kept
    }

    /// Whether this Mac has any Premium or Enhanced voice for your language, for the menus' hint.
    static var hasGoodVoice: Bool {
        let prefix = String(AVSpeechSynthesisVoice.currentLanguageCode().prefix(2))
        return AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix(prefix) && $0.quality != .default && !isPersonal($0) }
    }

    static func label(_ voice: AVSpeechSynthesisVoice) -> String {
        if isPersonal(voice) { return voice.name + " (Personal Voice)" }
        let quality: String
        switch voice.quality {
        case .premium: quality = "Premium"
        case .enhanced: quality = "Enhanced"
        default: quality = ""
        }
        let region = Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
        return [voice.name, quality.isEmpty ? region : quality + ", " + region].joined(separator: " · ")
    }
}

/// Settings' Voice card: plays a line in the chosen voice, and asks for Personal Voice.
@MainActor
final class VoicePreview: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = VoicePreview()
    @Published private(set) var isSpeaking = false
    @Published private(set) var status: String?
    /// Bumped when the list of voices may have changed (a Personal Voice allowed).
    @Published private(set) var voicesChanged = 0
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = true; status = nil
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = WispVoices.current()
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isSpeaking = false }
    }

    /// macOS 14+: whether MacSpaces may speak in your Personal Voice.
    var personalVoiceStatus: PersonalVoiceAccess {
        guard #available(macOS 14, *) else { return .unavailable }
        switch AVSpeechSynthesizer.personalVoiceAuthorizationStatus {
        case .authorized: return .allowed
        case .denied: return .denied
        case .unsupported: return .unavailable
        default: return .notAsked
        }
    }

    enum PersonalVoiceAccess { case unavailable, notAsked, denied, allowed }

    /// Asked only from the Use My Personal Voice button.
    func requestPersonalVoice() {
        guard #available(macOS 14, *) else { return }
        AVSpeechSynthesizer.requestPersonalVoiceAuthorization { status in
            Task { @MainActor in
                let voices = AVSpeechSynthesisVoice.speechVoices().filter(WispVoices.isPersonal)
                if status == .authorized, voices.isEmpty {
                    VoicePreview.shared.status = "Make a Personal Voice in System Settings, Accessibility, then choose it here."
                }
                VoicePreview.shared.voicesChanged += 1
            }
        }
    }
}
