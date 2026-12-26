import SwiftUI

struct ContentView: View {
    @ObservedObject var assistant: Assistant
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                StatusBar(assistant: assistant)
                if let banner = assistant.banner {
                    Banner(text: banner) { assistant.banner = nil }
                }
                CameraPreview(assistant: assistant)
                Transcript(lines: assistant.lines, partial: assistant.partial)
                if let request = assistant.pendingPermission {
                    PermissionCard(request: request) { allow in assistant.answerPermission(allow: allow) }
                }
                TalkButton(phase: assistant.phase) { assistant.talk() }
            }
            .padding()
            .navigationTitle("Glasses Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
            .sheet(isPresented: $showSettings, onDismiss: { assistant.connect() }) {
                SettingsView(assistant: assistant, settings: assistant.settings,
                             glasses: assistant.glasses, channel: assistant.channel)
            }
            .onAppear {
                if !assistant.settings.isReady { showSettings = true }
            }
        }
    }
}

private struct StatusBar: View {
    @ObservedObject var assistant: Assistant

    var body: some View {
        HStack {
            if assistant.settings.brain == .api {
                Label(assistant.settings.isReady ? "API key" : "API key missing", systemImage: "cloud")
                    .foregroundStyle(assistant.settings.isReady ? Color.green : Color.orange)
            } else {
                Label(assistant.channel.status.label, systemImage: "desktopcomputer")
                    .foregroundStyle(assistant.channel.status == .connected ? Color.green : Color.orange)
            }
            Spacer()
            Label(assistant.glasses.isHearing ? "Say \"Claude\"" : assistant.glasses.isStandby ? "Claude on standby" : assistant.glasses.isStreaming ? "Glasses live" : assistant.glasses.registrationLabel,
                  systemImage: "eyeglasses")
                .foregroundStyle(assistant.glasses.isHearing || assistant.glasses.isStreaming ? Color.green : Color.secondary)
        }
        .font(.footnote)
        .lineLimit(1)
    }
}

private struct Banner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Text(text).font(.footnote)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
        }
        .padding(10)
        .background(.orange.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct CameraPreview: View {
    @ObservedObject var assistant: Assistant

    var body: some View {
        let image = assistant.glasses.preview ?? assistant.lastPhoto
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                Text(placeholder).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
        }
        .frame(maxHeight: 220)
    }

    private var placeholder: String {
        switch assistant.settings.source {
        case .glasses: return "Glasses camera: \(assistant.glasses.streamState)"
        case .phone: return "Phone camera: a photo is taken with each question"
        case .none: return "No photo"
        }
    }
}

private struct Transcript: View {
    let lines: [Assistant.Line]
    let partial: String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(lines) { line in
                        Text(line.text)
                            .padding(8)
                            .background(line.fromClaude ? Color.blue.opacity(0.12) : Color.gray.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 10))
                            .frame(maxWidth: .infinity, alignment: line.fromClaude ? .leading : .trailing)
                            .id(line.id)
                    }
                    if !partial.isEmpty {
                        Text(partial).italic().foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .onChange(of: lines) { _, new in
                if let last = new.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }
}

private struct PermissionCard: View {
    let request: ServerMessage
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Claude is asking for permission").font(.headline)
            Text("\(request.tool_name ?? "") — \(request.description ?? "")").font(.subheadline)
            if let preview = request.input_preview, !preview.isEmpty {
                Text(preview).font(.caption.monospaced()).lineLimit(4).foregroundStyle(.secondary)
            }
            HStack {
                Button("Deny", role: .destructive) { answer(false) }.buttonStyle(.bordered)
                Spacer()
                Button("Allow") { answer(true) }.buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .background(.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TalkButton: View {
    let phase: Assistant.Phase
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
        .tint(phase == .listening ? Color.red : Color.accentColor)
    }

    private var title: String {
        switch phase {
        case .idle: return "Talk"
        case .listening: return "Listening… (tap to send)"
        case .sending: return "Sending…"
        case .waiting: return "Claude is thinking…"
        case .speaking: return "Interrupt and talk"
        }
    }

    private var icon: String {
        switch phase {
        case .idle: return "mic.fill"
        case .listening: return "waveform"
        case .sending, .waiting: return "hourglass"
        case .speaking: return "speaker.wave.2.fill"
        }
    }
}

struct SettingsView: View {
    let assistant: Assistant
    @ObservedObject var settings: Settings
    @ObservedObject var glasses: Glasses
    @ObservedObject var channel: ChannelClient
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Claude answers with", selection: $settings.brain) {
                        ForEach(Brain.allCases) { Text($0.label).tag($0) }
                    }
                    .onChange(of: settings.brain) { _, _ in assistant.connect() }
                    if settings.brain == .api {
                        SecureField("API key (sk-ant-…)", text: $settings.apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Picker("Model", selection: $settings.model) {
                            ForEach(ClaudeAPI.Model.allCases) { Text($0.label).tag($0) }
                        }
                        Link("Create a key", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                    }
                } header: {
                    Text("Claude")
                } footer: {
                    if settings.brain == .api {
                        Text("Each question is paid for with the key's credit, separately from your subscription. The key stays in this iPhone's Keychain and is only sent to Anthropic.")
                    }
                }

                if settings.brain == .computer {
                    Section {
                        TextField("wss://your-pc.your-tailnet.ts.net/ws", text: $settings.serverURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        SecureField("Token", text: $settings.token)
                        HStack {
                            Text(channel.status.label).font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button("Connect") { assistant.connect() }.disabled(!settings.isComplete)
                        }
                    } header: {
                        Text("Computer")
                    } footer: {
                        Text("On the PC, `npm run pair` in the server folder shows a QR code. Scan it with the iPhone camera and the app fills in both fields. Tailscale must be connected on this phone.")
                    }
                }

                Section("Glasses") {
                    LabeledContent("Status", value: glasses.registrationLabel)
                    LabeledContent("Camera", value: glasses.streamState)
                    if glasses.registration != .registered {
                        Button("Link the glasses (opens Meta AI)") { glasses.register() }
                            .disabled(!glasses.available)
                    } else {
                        if !glasses.cameraGranted {
                            Button("Allow the camera (opens Meta AI)") { glasses.requestCameraPermission() }
                        }
                        Toggle("Answer to \"Claude\" (hands-free)", isOn: $settings.handsFree)
                            .onChange(of: settings.handsFree) { _, _ in assistant.applyHandsFree() }
                        if settings.handsFree {
                            Picker("Standby after no questions", selection: $settings.standbyMinutes) {
                                ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) }
                                Text("Never").tag(0)
                            }
                        } else {
                            Button("Start the glasses camera") { glasses.startCamera() }
                        }
                        Button("Unlink the glasses", role: .destructive) { glasses.unregister() }
                    }
                }

                Section("Photo") {
                    Picker("Source", selection: $settings.source) {
                        ForEach(PhotoSource.allCases) { Text($0.label).tag($0) }
                    }
                    .onChange(of: settings.source) { _, _ in assistant.applySource() }
                    Toggle("Attach a photo to questions", isOn: $settings.sendPhoto)
                }

                Section {
                    Picker("Language", selection: $settings.language) {
                        ForEach(Settings.languages) { Text($0.name).tag($0.id) }
                    }
                    Picker("Claude's voice", selection: $settings.voiceID) {
                        Text("Automatic (best available)").tag("")
                        ForEach(Speaker.voices(for: settings.language), id: \.identifier) { voice in
                            Text("\(voice.name) (\(Speaker.qualityLabel(voice)))").tag(voice.identifier)
                        }
                    }
                    Button("Hear the voice") { assistant.sampleVoice() }
                    Toggle("Keep listening after each answer", isOn: $settings.continuousListening)
                } header: {
                    Text("Voice")
                } footer: {
                    Text("For a more natural voice: iPhone Settings → Accessibility → Spoken Content → Voices → English, then download an Enhanced or Premium voice. It will appear here.")
                }

                Section {
                    LabeledContent("Session", value: glasses.sessionState)
                    LabeledContent("Listening", value: glasses.hearingState)
                    LabeledContent("Glasses battery", value: glasses.battery)
                    LabeledContent("Keep-alive sound", value: AudioSession.needsSilence ? "yes" : "no")
                    LabeledContent("Glasses language", value: glasses.hearingLanguage)
                    LabeledContent("Heard", value: glasses.lastHeard)
                    LabeledContent("App", value: assistant.phaseDescription)
                    LabeledContent("Video", value: glasses.streamState)
                    LabeledContent("Glasses Wi-Fi", value: glasses.wifiVideoUnavailable ? "unavailable" : "no problem seen")
                    LabeledContent("Still photo", value: glasses.stillState)
                    LabeledContent("Last photo", value: glasses.lastPhotoRoute)
                    LabeledContent("Camera allowed", value: glasses.cameraGranted ? "yes" : "no")
                    LabeledContent("Glasses seen", value: "\(glasses.deviceCount)")
                    if let error = glasses.lastError {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Diagnostics")
                } footer: {
                    Text("Take a screenshot of this section while testing.")
                }

                Section {
                    LabeledContent("Version", value: Settings.buildDescription)
                    Link("Source code", destination: URL(string: "https://github.com/n1motv/glasses-channel")!)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("OK") { dismiss() }
            }
        }
    }
}
