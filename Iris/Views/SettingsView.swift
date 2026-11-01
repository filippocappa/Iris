import SwiftUI
import KeyboardShortcuts

// MARK: - Popover View (minimal)

struct SettingsView: View {
    @State private var selectedMode: SignalMode = .current

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Response Mode")
                .font(.caption)
                .foregroundColor(.secondary)

            Picker("", selection: $selectedMode) {
                ForEach(SignalMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: selectedMode) { _, newValue in
                SignalMode.current = newValue
            }

            Text(selectedMode.description)
                .font(.caption2)
                .foregroundColor(.secondary)

            Divider()

            Button("Settings...") {
                SettingsWindowController.show()
            }

            Divider()

            Button("Quit Iris") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding()
        .frame(width: 280)
        .onAppear {
            selectedMode = .current
        }
    }
}

// MARK: - Settings Window Controller

final class SettingsWindowController {
    private static var window: NSWindow?

    static func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsRoot = SettingsTabView()
        let hostingController = NSHostingController(rootView: settingsRoot)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Iris — Settings"
        win.minSize = NSSize(width: 600, height: 480)
        win.contentMinSize = NSSize(width: 600, height: 480)
        win.contentViewController = hostingController
        win.level = .floating
        win.center()
        win.isReleasedWhenClosed = false
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        window = win
    }
}

// MARK: - Settings Tab Enum

enum SettingsTab: String, CaseIterable {
    case general, models, prompt, language, haptics, history

    var label: String {
        switch self {
        case .general:  return "General"
        case .models:   return "Models"
        case .prompt:   return "Prompt"
        case .language: return "Language"
        case .haptics:  return "Haptics"
        case .history:  return "History"
        }
    }

    var icon: String {
        switch self {
        case .general:  return "gearshape"
        case .models:   return "arrow.triangle.swap"
        case .prompt:   return "text.bubble"
        case .language: return "globe"
        case .haptics:  return "hand.tap"
        case .history:  return "clock"
        }
    }
}

// MARK: - Tabbed Settings Root

struct SettingsTabView: View {
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            // Segmented tab bar
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11))
                            Text(tab.label)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            selectedTab == tab
                                ? Color.accentColor.opacity(0.2)
                                : Color.clear
                        )
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(selectedTab == tab ? .accentColor : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            // Tab content
            Group {
                switch selectedTab {
                case .general:  GeneralSettingsTab()
                case .models:   ModelsSettingsTab()
                case .prompt:   PromptSettingsTab()
                case .language: LanguageSettingsTab()
                case .haptics:  HapticsSettingsTab()
                case .history:  HistorySettingsTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 600, minHeight: 460)
    }
}

// MARK: - API Key Status

enum APIKeyStatus {
    case unconfigured
    case validating
    case configured
    case invalid

    var label: String {
        switch self {
        case .unconfigured: return "API key unconfigured"
        case .validating:   return "API key configuring..."
        case .configured:   return "API key configured"
        case .invalid:      return "API key incorrect"
        }
    }

    var dotColor: Color {
        switch self {
        case .unconfigured, .invalid: return .red
        case .validating:             return .yellow
        case .configured:             return .green
        }
    }
}

// MARK: - Tab 1: General

struct GeneralSettingsTab: View {
    @State private var keyStatus: APIKeyStatus = .unconfigured
    /// Why the last key the user tried was not saved; nil when there is nothing to report.
    @State private var keyRejectionMessage: String?
    @State private var apiKey: String = ""
    @State private var keyPreview: String = ""
    @State private var showSavedTick: Bool = false

    var body: some View {
        Form {
            Section {
                HStack {
                    // Status Dot
                    Circle()
                        .fill(keyStatus.dotColor)
                        .frame(width: 8, height: 8)
                        .opacity(keyStatus == .validating ? 0.5 : 1.0)
                        .animation(keyStatus == .validating ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true) : .default, value: keyStatus == .validating)
                    
                    Text(keyStatus.label)
                        .font(.headline)
                    
                    Spacer()
                    
                    // Preview text
                    if !keyPreview.isEmpty {
                        Text(keyPreview)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                        
                        // Trash button to manually clear
                        Button {
                            deleteKey()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                        .buttonStyle(.plain)
                        .help("Remove saved API key")
                    }
                }

                HStack {
                    SecureField("Paste your OpenRouter API key", text: $apiKey)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        validateAndSaveAPIKey()
                    } label: {
                        if keyStatus == .validating {
                            ProgressView().controlSize(.small)
                        } else if showSavedTick {
                            Image(systemName: "checkmark").foregroundColor(.green)
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(apiKey.isEmpty || keyStatus == .validating)
                }
                
                // Helper text for errors
                if let keyRejectionMessage {
                    Text(keyRejectionMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("OpenRouter API Key")
            }

            Section {
                HStack { Text("Capture"); Spacer(); KeyboardShortcuts.Recorder(for: .captureQuestion) }
                HStack { Text("Hard Exit"); Spacer(); KeyboardShortcuts.Recorder(for: .hardExit) }
                HStack { Text("Soft Restart"); Spacer(); KeyboardShortcuts.Recorder(for: .softRestart) }
            } header: {
                Text("Shortcuts")
            }
        }
        .formStyle(.grouped)
        .onAppear {
            refreshKeyStatus()
        }
    }

    private func refreshKeyStatus() {
        if let existingKey = KeychainManager.getAPIKey(), !existingKey.isEmpty {
            keyStatus = .configured
            keyPreview = formatPreview(for: existingKey)
        } else {
            keyStatus = .unconfigured
            keyPreview = ""
        }
    }
    
    private func deleteKey() {
        KeychainManager.deleteAPIKey()
        apiKey = ""
        keyPreview = ""
        keyStatus = .unconfigured
        keyRejectionMessage = nil
        NotificationCenter.default.post(name: .irisAPIKeyChanged, object: nil)
    }

    private func validateAndSaveAPIKey() {
        // No auto-trim, just raw input
        let inputKey = apiKey
        
        guard !inputKey.isEmpty else { return }

        keyStatus = .validating
        keyRejectionMessage = nil

        Task {
            let validator = APIKeyValidator()
            let result = await validator.validate(apiKey: inputKey)

            await MainActor.run {
                switch result {
                case .valid:
                    do {
                        // SUCCESS: Save new key
                        try KeychainManager.setAPIKey(inputKey)
                        
                        keyPreview = formatPreview(for: inputKey)
                        keyStatus = .configured
                        
                        apiKey = ""
                        showSavedTick = true
                        
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            showSavedTick = false
                        }
                        
                        NotificationCenter.default.post(name: .irisAPIKeyChanged, object: nil)
                        
                    } catch {
                        // Saving failed; the previously saved key (if any) may be gone.
                        refreshKeyStatus()
                        keyRejectionMessage = "Couldn't save the key to the Keychain."
                        NotificationCenter.default.post(name: .irisAPIKeyChanged, object: nil)
                    }

                case .unauthorized, .forbidden, .networkError, .unexpectedStatus:
                    // Keep whatever key was already saved: a typo or a network
                    // blip shouldn't break a working setup.
                    refreshKeyStatus()
                    if keyStatus == .unconfigured { keyStatus = .invalid }
                    keyRejectionMessage = rejectionMessage(for: result)
                }
            }
        }
    }
    
    private func rejectionMessage(for result: APIKeyValidator.ValidationResult) -> String {
        let kept = keyPreview.isEmpty ? "" : " Your saved key was kept."
        switch result {
        case .unauthorized, .forbidden:
            return "OpenRouter rejected that key.\(kept)"
        case .networkError:
            return "Couldn't reach OpenRouter to check the key.\(kept)"
        case .unexpectedStatus(let code):
            return "OpenRouter returned HTTP \(code) while checking the key.\(kept)"
        case .valid:
            return ""
        }
    }
    
    private func formatPreview(for key: String) -> String {
        if key.count <= 8 { return "••••••••" }
        return String(key.prefix(4)) + "..." + String(key.suffix(4))
    }
}

// MARK: - Tab 2: Models

struct ModelsSettingsTab: View {
    @State private var models: [AppConstants.ModelEntry] = []
    @State private var validModelIDs: Set<String> = []
    @State private var isLoadingModels: Bool = false

    private var enabledCount: Int {
        models.filter(\.isEnabled).count
    }

    var body: some View {
        Form {
            Section {
                ForEach(Array(models.enumerated()), id: \.element.id) { index, entry in
                    HStack(spacing: 8) {
                        // Priority number
                        if entry.isEnabled {
                            let rank = models.prefix(through: index)
                                .filter(\.isEnabled).count
                            Text("\(rank)")
                                .font(.system(.body, design: .rounded, weight: .bold))
                                .foregroundColor(.secondary)
                                .frame(width: 20)
                        } else {
                            Text("—")
                                .foregroundColor(.secondary.opacity(0.3))
                                .frame(width: 20)
                        }

                        // Validation dot
                        Circle()
                            .fill(validationColor(for: entry.modelID))
                            .frame(width: 6, height: 6)
                            .help(validationTooltip(for: entry.modelID))

                        // Editable model identifier
                        TextField("model-id", text: modelIDBinding(at: index))
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))

                        // Move up
                        Button {
                            guard index > 0 else { return }
                            models.swapAt(index, index - 1)
                            save()
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .disabled(index == 0)
                        .foregroundColor(index == 0 ? .secondary.opacity(0.3) : .secondary)

                        // Move down
                        Button {
                            guard index < models.count - 1 else { return }
                            models.swapAt(index, index + 1)
                            save()
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .disabled(index == models.count - 1)
                        .foregroundColor(index == models.count - 1 ? .secondary.opacity(0.3) : .secondary)

                        // Enable / disable
                        Toggle("", isOn: enabledBinding(at: index))
                            .labelsHidden()

                        // Delete
                        Button {
                            models.remove(at: index)
                            save()
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundColor(.red.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                        .disabled(models.count <= 1)
                    }
                }

                Button {
                    models.append(AppConstants.ModelEntry(modelID: "", isEnabled: true))
                    save()
                } label: {
                    Label("Add Model", systemImage: "plus")
                }
            } header: {
                HStack {
                    Text("Fallback Chain")
                    Spacer()
                    if isLoadingModels {
                        ProgressView().controlSize(.small)
                    }
                }
            } footer: {
                Text("Models are tried in order. Green dot = verified on OpenRouter.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            models = AppConstants.loadModelEntries()
            fetchAvailableModels()
        }
    }

    private func modelIDBinding(at index: Int) -> Binding<String> {
        Binding(
            get: { models[index].modelID },
            set: { newValue in
                models[index].modelID = newValue
                save()
            }
        )
    }

    private func enabledBinding(at index: Int) -> Binding<Bool> {
        Binding(
            get: { models[index].isEnabled },
            set: { newValue in
                // Don't allow disabling the last enabled model
                if !newValue && enabledCount <= 1 { return }
                models[index].isEnabled = newValue
                save()
            }
        )
    }

    private func save() {
        if let data = try? JSONEncoder().encode(models) {
            UserDefaults.standard.set(data, forKey: AppConstants.modelConfigKey)
        }
    }
    
    // MARK: - Dynamic Model Validation
    
    private func fetchAvailableModels() {
        guard validModelIDs.isEmpty else { return }
        isLoadingModels = true
        
        guard let url = URL(string: "https://openrouter.ai/api/v1/models") else { return }
        
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                // Decode off the main actor if possible, but keeping it simple for SwiftUI
                // The structs are now Sendable, so this is safe.
                let response = try JSONDecoder().decode(OpenRouterList.self, from: data)
                let ids = Set(response.data.map { $0.id })
                
                await MainActor.run {
                    self.validModelIDs = ids
                    self.isLoadingModels = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingModels = false
                    print("[Iris] Failed to fetch models: \(error.localizedDescription)")
                }
            }
        }
    }
    
    private func validationColor(for modelID: String) -> Color {
        if modelID.isEmpty { return .red }
        // If we haven't loaded the list yet, assume green (optimistic) to not annoy user
        if validModelIDs.isEmpty { return .green }
        return validModelIDs.contains(modelID) ? .green : .red
    }
    
    private func validationTooltip(for modelID: String) -> String {
        if validModelIDs.isEmpty { return "Loading model list..." }
        return validModelIDs.contains(modelID) ? "Valid Model ID" : "Invalid or unknown Model ID"
    }
}

// MARK: - Tab 3: Prompt

struct PromptSettingsTab: View {
    @State private var promptText: String = ""
    @State private var showSaved: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("System Prompt")
                .font(.headline)

            Text("Use {OCR_TEXT} where the captured text should be inserted.")
                .font(.caption)
                .foregroundColor(.secondary)

            TextEditor(text: $promptText)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 260)

            HStack {
                Button("Reset to Default") {
                    promptText = AppConstants.defaultPrompt
                }

                Spacer()

                if showSaved {
                    Text("Saved")
                        .font(.caption)
                        .foregroundColor(.green)
                }

                Button("Save") {
                    UserDefaults.standard.set(promptText, forKey: "customPrompt")
                    showSaved = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        showSaved = false
                    }
                }
                .keyboardShortcut("s", modifiers: .command)
            }
        }
        .padding()
        .onAppear {
            promptText = UserDefaults.standard.string(forKey: "customPrompt")
                ?? AppConstants.defaultPrompt
        }
    }
}

// MARK: - Tab 4: Language

struct LanguageSettingsTab: View {

    struct OCRLanguage: Identifiable {
        let id: String   // e.g. "it-IT"
        let label: String // e.g. "Italian"
    }

    private let availableLanguages: [OCRLanguage] = [
        OCRLanguage(id: "it-IT", label: "Italian"),
        OCRLanguage(id: "en-US", label: "English"),
        OCRLanguage(id: "fr-FR", label: "French"),
        OCRLanguage(id: "de-DE", label: "German"),
        OCRLanguage(id: "es-ES", label: "Spanish"),
        OCRLanguage(id: "pt-BR", label: "Portuguese"),
    ]

    @State private var selectedLanguages: Set<String> = []

    var body: some View {
        Form {
            Section {
                ForEach(availableLanguages) { lang in
                    Toggle(lang.label, isOn: Binding(
                        get: { selectedLanguages.contains(lang.id) },
                        set: { isOn in
                            if isOn {
                                selectedLanguages.insert(lang.id)
                            } else {
                                // Keep at least one language
                                if selectedLanguages.count > 1 {
                                    selectedLanguages.remove(lang.id)
                                }
                            }
                            save()
                        }
                    ))
                }
            } header: {
                Text("OCR Recognition Languages")
            } footer: {
                Text("Select which languages the OCR engine should recognize. At least one language must be selected.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            let saved = UserDefaults.standard.stringArray(forKey: "ocrLanguages")
                ?? ["it-IT", "en-US"]
            selectedLanguages = Set(saved)
        }
    }

    private func save() {
        let ordered = availableLanguages
            .map(\.id)
            .filter { selectedLanguages.contains($0) }
        UserDefaults.standard.set(ordered, forKey: "ocrLanguages")
    }
}

// MARK: - Tab 5: Haptics

struct HapticsSettingsTab: View {
    @State private var hapticSendingToLLM: Bool = true
    @State private var answerTapDelay: Double = 300   // ms

    var body: some View {
        Form {
            Section {
                Toggle("Tap when sending to LLM", isOn: $hapticSendingToLLM)
                    .onChange(of: hapticSendingToLLM) { _, val in
                        UserDefaults.standard.set(val, forKey: "hapticSendingToLLM")
                    }
            } header: {
                Text("Pipeline Haptic")
            } footer: {
                Text("A single tap right before the question is sent to the LLM, so you know processing has started.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Answer Tap Delay: \(Int(answerTapDelay))ms")
                    Slider(value: $answerTapDelay, in: 100...800, step: 50)
                        .onChange(of: answerTapDelay) { _, val in
                            UserDefaults.standard.set(val / 1000.0, forKey: "answerTapDelay")
                        }
                }
            } header: {
                Text("Timing")
            } footer: {
                Text("Time between each answer tap (A = 1 tap, B = 2, C = 3, D = 4).")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            let defaults = UserDefaults.standard

            hapticSendingToLLM = defaults.object(forKey: "hapticSendingToLLM") == nil
                ? true
                : defaults.bool(forKey: "hapticSendingToLLM")

            let storedAnswerDelay = defaults.double(forKey: "answerTapDelay")
            answerTapDelay = storedAnswerDelay > 0 ? storedAnswerDelay * 1000 : 300
        }
    }
}

// MARK: - Tab 6: History

struct HistorySettingsTab: View {
    @State private var entries: [HistoryManager.Entry] = []
    @State private var selectedEntryID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            if entries.isEmpty {
                Spacer()
                Text("No history yet.")
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                List(selection: $selectedEntryID) {
                    ForEach(entries) { entry in
                        HistoryRow(entry: entry, isExpanded: selectedEntryID == entry.id)
                            .tag(entry.id)
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            HStack {
                Text("\(entries.count) entries")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                Button("Refresh") {
                    entries = HistoryManager.loadAll()
                }

                Button("Clear History") {
                    HistoryManager.clear()
                    entries = []
                    selectedEntryID = nil
                }
                .disabled(entries.isEmpty)
            }
            .padding(10)
        }
        .onAppear {
            entries = HistoryManager.loadAll()
        }
    }
}

struct HistoryRow: View {
    let entry: HistoryManager.Entry
    let isExpanded: Bool

    private var dateString: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: entry.date)
    }

    private var firstLine: String {
        let line = entry.ocrText.components(separatedBy: "\n").first ?? ""
        return String(line.prefix(80))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.answer)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundColor(entry.answer == "?" ? .red : .accentColor)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(firstLine)
                        .font(.callout)
                        .lineLimit(1)

                    Text(dateString)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            if isExpanded {
                Divider()

                Group {
                    Text("OCR Text:")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text(entry.ocrText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(6)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(4)

                    Text("LLM Reasoning:")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text(entry.reasoning)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(6)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(4)

                    Text("Confidence: \(String(format: "%.0f%%", entry.confidence * 100))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.leading, 32)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - API Response Models
// These must be outside the View structs and marked Sendable to satisfy Swift 6 concurrency

struct OpenRouterList: Codable, Sendable {
    let data: [OpenRouterModel]
}

struct OpenRouterModel: Codable, Sendable {
    let id: String
}
