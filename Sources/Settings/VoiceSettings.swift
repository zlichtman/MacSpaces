import AVFoundation
import SwiftUI

/// Settings → Tsukumo → Voice: the voice the agent's spoken answers use (`wisp.voice`): Automatic,
/// one of this Mac's better voices (`WispVoices.choices()`) or a Personal Voice, with Play to hear
/// it. Nothing is asked until Use My Personal Voice is pressed.
struct VoiceSettings: View {
    let agent: String
    @AppStorage(WidgetOptions.Keys.wispVoice) private var voiceID = ""
    @ObservedObject private var preview = VoicePreview.shared
    @State private var voices: [AVSpeechSynthesisVoice] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Picker("\(agent)'s voice", selection: $voiceID) {
                    Text("Automatic").tag("")
                    // A saved voice that's no longer installed speaks as Automatic; it's shown so the
                    // picker never looks empty.
                    if !voiceID.isEmpty, !voices.contains(where: { $0.identifier == voiceID }) {
                        Text("Automatic").tag(voiceID)
                    }
                    ForEach(voices, id: \.identifier) { voice in
                        Text(WispVoices.label(voice)).tag(voice.identifier)
                    }
                }
                Button(preview.isSpeaking ? "Stop" : "Play") {
                    if preview.isSpeaking { preview.stop() } else { preview.play("Hi, I'm \(agent). This is how I'll answer you.") }
                }
                .buttonStyle(.settings(.secondary))
            }
            if preview.personalVoiceStatus == .notAsked {
                Button("Use My Personal Voice") { preview.requestPersonalVoice() }
                    .buttonStyle(.settings(.secondary))
            }
            SettingsCaption(WispVoices.hasGoodVoice
                            ? "Answers you asked aloud are spoken on this Mac."
                            : "For a better voice, download a Premium or Enhanced one in System Settings, Accessibility, Spoken Content.")
            if let status = preview.status { SettingsCaption(status) }
        }
        .onAppear { voices = WispVoices.choices() }
        .onChange(of: preview.voicesChanged) { _ in voices = WispVoices.choices() }
    }
}
