import SwiftUI

struct AskTabView: View {
    @ObservedObject var aiService: AIService
    @State private var subMode: SubMode = .chat
    @State private var newMCPName: String = ""
    @State private var newMCPEndpoint: String = ""

    enum SubMode: String, CaseIterable {
        case chat = "Chat"
        case companion = "Typing Companion"
        case setup = "MCP & Keys"
    }

    var body: some View {
        VStack(spacing: 10) {
            // Header: Provider pills + Submode + Clap-to-Wake
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(AIProviderKind.allCases) { provider in
                        Button {
                            aiService.selectedProvider = provider
                        } label: {
                            Text(provider.rawValue)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(aiService.selectedProvider == provider ? .black : .white.opacity(0.78))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(aiService.selectedProvider == provider ? provider.badgeColor : Color.white.opacity(0.07))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                Picker("", selection: $subMode) {
                    ForEach(SubMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                Button {
                    aiService.includeMacContext.toggle()
                } label: {
                    Image(systemName: aiService.includeMacContext ? "laptopcomputer.and.arrow.down" : "laptopcomputer")
                        .font(.system(size: 11))
                        .foregroundColor(aiService.includeMacContext ? .black : .white.opacity(0.75))
                        .padding(6)
                        .background(aiService.includeMacContext ? Color.green.opacity(0.85) : Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Include live MacBook context (Calendar, Clipboard, Battery, Disk)")

                Button {
                    aiService.toggleClapToWake()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: aiService.isClapToWakeEnabled ? "hands.clap.fill" : "hands.clap")
                            .font(.system(size: 11))
                        Text("Clap")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(aiService.isClapToWakeEnabled ? .black : .white.opacity(0.8))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(aiService.isClapToWakeEnabled ? Color.orange : Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Toggle Clap-to-Wake hands-free summon")
            }

            switch subMode {
            case .chat:
                chatBody
            case .companion:
                companionBody
            case .setup:
                setupBody
            }
        }
    }

    private var chatBody: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(aiService.messages) { msg in
                            HStack {
                                if msg.isUser { Spacer(minLength: 60) }
                                VStack(alignment: .leading, spacing: 2) {
                                    if !msg.isUser, let prov = msg.provider {
                                        Text(prov.rawValue)
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundColor(prov.badgeColor)
                                    }
                                    Text(msg.text)
                                        .font(.system(size: 12))
                                        .foregroundColor(.white)
                                        .textSelection(.enabled)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(msg.isUser ? Color.orange.opacity(0.28) : Color.white.opacity(0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                                if !msg.isUser { Spacer(minLength: 40) }
                            }
                            .id(msg.id)
                        }
                        if aiService.isLoading {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Thinking with \(aiService.selectedProvider.rawValue)...")
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                        }
                    }
                }
                .onChange(of: aiService.messages.count) { _, _ in
                    if let last = aiService.messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    aiService.toggleVoiceDictation()
                } label: {
                    Image(systemName: aiService.isListeningVoice ? "waveform.circle.fill" : "mic.fill")
                        .font(.system(size: 15))
                        .foregroundColor(aiService.isListeningVoice ? .red : .white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Voice dictation")

                TextField(aiService.voiceStatus ?? "Ask \(aiService.selectedProvider.rawValue) or dictate with Voice...", text: $aiService.promptText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundColor(.white)
                    .onSubmit {
                        aiService.sendPrompt()
                    }

                if aiService.isClapToWakeEnabled || aiService.isListeningVoice {
                    Capsule()
                        .fill(Color.orange)
                        .frame(width: max(6, aiService.micLevel * 32), height: 5)
                }

                Button {
                    aiService.sendPrompt()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(aiService.promptText.isEmpty ? .white.opacity(0.3) : .orange)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var companionBody: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Fix writing or rewrite text from any app")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Button("From Clipboard") {
                    aiService.loadClipboardIntoCompanion()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.1))
                .foregroundColor(.white)
                .clipShape(Capsule())
            }

            HStack(spacing: 10) {
                TextEditor(text: $aiService.companionDraft)
                    .font(.system(size: 11.5))
                    .scrollContentBackground(.hidden)
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                TextEditor(text: .constant(aiService.companionOutput.isEmpty ? "Rewritten output appears here..." : aiService.companionOutput))
                    .font(.system(size: 11.5))
                    .scrollContentBackground(.hidden)
                    .foregroundColor(aiService.companionOutput.isEmpty ? .white.opacity(0.4) : .white)
                    .padding(8)
                    .background(Color.white.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 6) {
                ForEach(AIService.RewriteMode.allCases, id: \.self) { mode in
                    Button(mode.rawValue) {
                        aiService.runTypingCompanion(mode: mode)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.orange.opacity(0.25))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                }
                Spacer()
                Button("Copy Output") {
                    aiService.copyCompanionOutput()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white)
                .foregroundColor(.black)
                .clipShape(Capsule())
            }
        }
    }

    private var setupBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("AI Provider Keys (Stored in macOS Keychain)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))

                keyRow(title: "OpenAI", binding: Binding(
                    get: { aiService.openAIKey },
                    set: { aiService.saveAPIKey($0, for: .openAI) }
                ))
                keyRow(title: "Claude", binding: Binding(
                    get: { aiService.claudeKey },
                    set: { aiService.saveAPIKey($0, for: .claude) }
                ))
                keyRow(title: "Gemini", binding: Binding(
                    get: { aiService.geminiKey },
                    set: { aiService.saveAPIKey($0, for: .gemini) }
                ))

                Divider().background(Color.white.opacity(0.15))

                Text("MCP Servers (Connect Your Tools)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))

                ForEach(aiService.mcpServers) { server in
                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(
                            get: { server.enabled },
                            set: { _ in aiService.toggleMCPServer(server) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(server.name)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.white)
                            Text(server.endpoint)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            aiService.removeMCPServer(server)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(7)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                HStack(spacing: 6) {
                    TextField("Server name", text: $newMCPName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                    TextField("stdio:// or http://...", text: $newMCPEndpoint)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                    Button("Add MCP") {
                        aiService.addMCPServer(name: newMCPName, endpoint: newMCPEndpoint)
                        newMCPName = ""
                        newMCPEndpoint = ""
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white)
                    .foregroundColor(.black)
                    .clipShape(Capsule())
                }
            }
        }
    }

    private func keyRow(title: String, binding: Binding<String>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
                .frame(width: 58, alignment: .leading)
            SecureField("Paste \(title) API key...", text: binding)
                .textFieldStyle(.plain)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }
}
