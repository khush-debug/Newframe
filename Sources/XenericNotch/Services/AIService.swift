import Foundation
import AVFoundation
import Speech
import AppKit

@MainActor
final class AIService: ObservableObject {
    @Published var selectedProvider: AIProviderKind = .openAI
    @Published var messages: [ChatMessage] = [
        ChatMessage(isUser: false, text: "Ask anything with live MacBook context (Calendar, Reminders, Clipboard, Battery & Disk), or switch to Mac Local if Ollama is running.", provider: .openAI)
    ]
    @Published var promptText: String = ""
    @Published var isLoading: Bool = false
    @Published var includeMacContext: Bool = true
    @Published var localOllamaModels: [String] = []
    @Published var selectedLocalModel: String = "llama3.2"

    weak var systemData: SystemDataService?
    weak var calendarService: CalendarService?

    // Typing companion
    @Published var companionDraft: String = ""
    @Published var companionOutput: String = ""

    // API Keys (stored in macOS Keychain)
    @Published var openAIKey: String = KeychainHelper.load(key: "openai_api_key")
    @Published var claudeKey: String = KeychainHelper.load(key: "claude_api_key")
    @Published var geminiKey: String = KeychainHelper.load(key: "gemini_api_key")

    // MCP Servers
    @Published var mcpServers: [MCPServerConfig] = []

    // Voice & Clap-to-Wake
    @Published var isListeningVoice: Bool = false
    @Published var isClapToWakeEnabled: Bool = false
    @Published var micLevel: CGFloat = 0.0
    @Published var voiceStatus: String?

    var onClapWakeDetected: (() -> Void)?

    private var audioEngine: AVAudioEngine?
    private var speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var lastClapTime: Date = .distantPast
    private var previousRMS: Float = 0

    private let mcpDefaultsKey = "xeneric_notch_mcp_servers"

    init(systemData: SystemDataService? = nil, calendarService: CalendarService? = nil) {
        self.systemData = systemData
        self.calendarService = calendarService
        loadMCPServers()
        detectLocalOllamaModels()
    }

    func detectLocalOllamaModels() {
        Task {
            guard let url = URL(string: "http://127.0.0.1:11434/api/tags") else { return }
            var req = URLRequest(url: url)
            req.timeoutInterval = 1.5
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else {
                return
            }
            let names = models.compactMap { $0["name"] as? String }
            if !names.isEmpty {
                self.localOllamaModels = names
                self.selectedLocalModel = names[0]
            }
        }
    }

    func saveAPIKey(_ value: String, for provider: AIProviderKind) {
        switch provider {
        case .openAI:
            openAIKey = value
            KeychainHelper.save(key: "openai_api_key", value: value)
        case .claude:
            claudeKey = value
            KeychainHelper.save(key: "claude_api_key", value: value)
        case .gemini:
            geminiKey = value
            KeychainHelper.save(key: "gemini_api_key", value: value)
        case .localOllama:
            break
        }
    }

    func currentKey(for provider: AIProviderKind) -> String {
        switch provider {
        case .openAI: return openAIKey
        case .claude: return claudeKey
        case .gemini: return geminiKey
        case .localOllama: return "local"
        }
    }

    private func buildMacContextString() -> String {
        var lines: [String] = []
        if let sys = systemData {
            lines.append("Active App: \(sys.frontmostAppName)")
            if sys.hasBattery {
                lines.append("Battery: \(sys.batteryLevel)% (\(sys.isCharging ? "Charging" : "On Battery"))")
            }
            lines.append("SSD Storage: \(sys.diskSummary)")
            lines.append("Audio Output: \(sys.audioOutputDeviceName) (\(Int(sys.systemVolume * 100))%)")
            if let clip = sys.clipboardHistory.first {
                lines.append("Latest Clipboard: \(String(clip.preview.prefix(240)))")
            }
        }
        if let cal = calendarService {
            if !cal.events.isEmpty {
                let evList = cal.events.prefix(5).map { "\($0.title) (\($0.timeRangeString))" }.joined(separator: "; ")
                lines.append("Upcoming Events: \(evList)")
            }
            if !cal.reminders.isEmpty {
                let remList = cal.reminders.prefix(5).map { $0.title }.joined(separator: "; ")
                lines.append("Open Reminders: \(remList)")
            }
        }
        return lines.isEmpty ? "" : "[Live MacBook Context]\n" + lines.joined(separator: "\n") + "\n\n"
    }

    func sendPrompt(_ customText: String? = nil) {
        let input = (customText ?? promptText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !isLoading else { return }

        if customText == nil {
            promptText = ""
        }
        messages.append(ChatMessage(isUser: true, text: input, provider: nil))
        isLoading = true

        let provider = selectedProvider
        let apiKey = currentKey(for: provider)
        let activeMCPs = mcpServers.filter(\.enabled).map(\.name)
        let finalPrompt = includeMacContext ? (buildMacContextString() + input) : input

        Task {
            let reply = await queryProvider(provider, apiKey: apiKey, prompt: finalPrompt, activeMCPs: activeMCPs)
            self.messages.append(ChatMessage(isUser: false, text: reply, provider: provider))
            self.isLoading = false
        }
    }

    enum RewriteMode: String, CaseIterable {
        case fixGrammar = "Fix Writing"
        case concise = "Make Concise"
        case professional = "Professional"
        case friendly = "Friendly"
    }

    func loadClipboardIntoCompanion() {
        if let str = NSPasteboard.general.string(forType: .string) {
            companionDraft = str
        }
    }

    func runTypingCompanion(mode: RewriteMode) {
        let source = companionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else {
            companionOutput = "Paste or type text first (or click 'From Clipboard')."
            return
        }

        let provider = selectedProvider
        let apiKey = currentKey(for: provider)

        if apiKey.isEmpty {
            let cleaned = source
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            companionOutput = "[\(mode.rawValue) • Add a \(provider.rawValue) key or switch to Mac Local (Ollama)]\n\n\(cleaned)"
            return
        }

        isLoading = true
        let systemInstruction: String
        switch mode {
        case .fixGrammar:
            systemInstruction = "Fix grammar, spelling, and punctuation while preserving the original meaning and tone. Return only the revised text."
        case .concise:
            systemInstruction = "Rewrite this to be crisp, clear, and concise. Return only the revised text."
        case .professional:
            systemInstruction = "Rewrite this in a polished, professional tone. Return only the revised text."
        case .friendly:
            systemInstruction = "Rewrite this in a warm, friendly, approachable tone. Return only the revised text."
        }

        Task {
            let result = await queryProvider(provider, apiKey: apiKey, prompt: "\(systemInstruction)\n\nText:\n\(source)", activeMCPs: [])
            self.companionOutput = result
            self.isLoading = false
        }
    }

    func copyCompanionOutput() {
        guard !companionOutput.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(companionOutput, forType: .string)
    }

    // MARK: - MCP Server Config
    func addMCPServer(name: String, endpoint: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedEndpoint.isEmpty else { return }
        mcpServers.append(MCPServerConfig(name: trimmedName, endpoint: trimmedEndpoint, enabled: true))
        saveMCPServers()
    }

    func toggleMCPServer(_ server: MCPServerConfig) {
        guard let idx = mcpServers.firstIndex(where: { $0.id == server.id }) else { return }
        mcpServers[idx].enabled.toggle()
        saveMCPServers()
    }

    func removeMCPServer(_ server: MCPServerConfig) {
        mcpServers.removeAll { $0.id == server.id }
        saveMCPServers()
    }

    private func loadMCPServers() {
        if let data = UserDefaults.standard.data(forKey: mcpDefaultsKey),
           let decoded = try? JSONDecoder().decode([MCPServerConfig].self, from: data) {
            mcpServers = decoded
        } else {
            mcpServers = [
                MCPServerConfig(name: "Filesystem MCP", endpoint: "stdio://npx @modelcontextprotocol/server-filesystem", enabled: true),
                MCPServerConfig(name: "Calendar & Notes", endpoint: "http://localhost:3333/mcp", enabled: false)
            ]
        }
    }

    private func saveMCPServers() {
        if let data = try? JSONEncoder().encode(mcpServers) {
            UserDefaults.standard.set(data, forKey: mcpDefaultsKey)
        }
    }

    // MARK: - Voice & Clap-to-Wake
    func toggleClapToWake() {
        isClapToWakeEnabled.toggle()
        if isClapToWakeEnabled {
            requestMicAndStartEngine(transcribe: false)
        } else if !isListeningVoice {
            stopAudioEngine()
        }
    }

    func toggleVoiceDictation() {
        if isListeningVoice {
            isListeningVoice = false
            recognitionRequest?.endAudio()
            recognitionTask?.cancel()
            recognitionTask = nil
            recognitionRequest = nil
            if !isClapToWakeEnabled {
                stopAudioEngine()
            }
            voiceStatus = nil
        } else {
            SFSpeechRecognizer.requestAuthorization { [weak self] status in
                Task { @MainActor in
                    guard let self else { return }
                    guard status == .authorized else {
                        self.voiceStatus = "Speech recognition permission needed in System Settings."
                        return
                    }
                    self.isListeningVoice = true
                    self.voiceStatus = "Listening..."
                    self.requestMicAndStartEngine(transcribe: true)
                }
            }
        }
    }

    private func requestMicAndStartEngine(transcribe: Bool) {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.voiceStatus = "Microphone access denied."
                    self.isClapToWakeEnabled = false
                    self.isListeningVoice = false
                    return
                }
                self.startAudioEngine(transcribe: transcribe)
            }
        }
    }

    private func startAudioEngine(transcribe: Bool) {
        stopAudioEngine()
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        if transcribe {
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            self.recognitionRequest = req
            self.recognitionTask = speechRecognizer?.recognitionTask(with: req) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.promptText = result.bestTranscription.formattedString
                    }
                    if error != nil || (result?.isFinal == true) {
                        self.isListeningVoice = false
                        self.voiceStatus = nil
                    }
                }
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frames = Int(buffer.frameLength)
            guard frames > 0 else { return }

            var sumSquares: Float = 0
            var peak: Float = 0
            for i in 0..<frames {
                let sample = abs(channelData[i])
                sumSquares += sample * sample
                if sample > peak { peak = sample }
            }
            let rms = sqrt(sumSquares / Float(frames))

            Task { @MainActor in
                guard let self else { return }
                self.micLevel = min(CGFloat(rms * 10), 1.0)
                if self.isClapToWakeEnabled {
                    let now = Date()
                    if peak > 0.38 && rms > self.previousRMS * 2.8 && now.timeIntervalSince(self.lastClapTime) > 1.8 {
                        self.lastClapTime = now
                        self.onClapWakeDetected?()
                    }
                }
                self.previousRMS = max(rms, 0.01)
            }
        }

        do {
            try engine.start()
            self.audioEngine = engine
        } catch {
            voiceStatus = "Audio engine error: \(error.localizedDescription)"
        }
    }

    private func stopAudioEngine() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        micLevel = 0
    }

    // MARK: - Provider HTTP Calls
    private func queryProvider(_ provider: AIProviderKind, apiKey: String, prompt: String, activeMCPs: [String]) async -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider != .localOllama && key.isEmpty {
            let mcpNote = activeMCPs.isEmpty ? "" : " (Active MCP tools: \(activeMCPs.joined(separator: ", ")))"
            return "Add your \(provider.rawValue) API key in MCP & Keys, or switch to Mac Local (Ollama) to run completely on your MacBook\(mcpNote)."
        }

        do {
            switch provider {
            case .openAI:
                return try await callOpenAI(key: key, prompt: prompt)
            case .claude:
                return try await callClaude(key: key, prompt: prompt)
            case .gemini:
                return try await callGemini(key: key, prompt: prompt)
            case .localOllama:
                return try await callLocalOllama(prompt: prompt)
            }
        } catch {
            return "[\(provider.rawValue) Error] \(error.localizedDescription)"
        }
    }

    private func callLocalOllama(prompt: String) async throws -> String {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/generate")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": selectedLocalModel,
            "prompt": prompt,
            "stream": false
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let response = json["response"] as? String {
            return response
        }
        return "Local Ollama didn't return a response. Make sure Ollama is running on your MacBook (`ollama serve`)."
    }

    private func callOpenAI(key: String, prompt: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": AIProviderKind.openAI.defaultModel,
            "messages": [["role": "user", "content": prompt]],
            "max_tokens": 500
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any],
           let content = msg["content"] as? String {
            return content
        }
        return String(data: data, encoding: .utf8) ?? "Empty response"
    }

    private func callClaude(key: String, prompt: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": AIProviderKind.claude.defaultModel,
            "max_tokens": 500,
            "messages": [["role": "user", "content": prompt]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let contentArr = json["content"] as? [[String: Any]],
           let text = contentArr.first?["text"] as? String {
            return text
        }
        return String(data: data, encoding: .utf8) ?? "Empty response"
    }

    private func callGemini(key: String, prompt: String) async throws -> String {
        let urlString = "https://generativelanguage.googleapis.com/v1beta/models/\(AIProviderKind.gemini.defaultModel):generateContent?key=\(key)"
        var req = URLRequest(url: URL(string: urlString)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let candidates = json["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]],
           let text = parts.first?["text"] as? String {
            return text
        }
        return String(data: data, encoding: .utf8) ?? "Empty response"
    }
}
