import Foundation

nonisolated enum AppConstants {
    static let openRouterEndpoint = URL(
        string: "https://openrouter.ai/api/v1/chat/completions"
    )!

    static let openRouterAuthKeyEndpoint = URL(
        string: "https://openrouter.ai/api/v1/auth/key"
    )!

    // MARK: - Models

    struct ModelEntry: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var modelID: String
        var isEnabled: Bool
    }

    static let modelConfigKey = "modelConfig"

    static let defaultModelEntries: [ModelEntry] = [
        ModelEntry(modelID: "google/gemini-3-flash-preview", isEnabled: true),
        ModelEntry(modelID: "anthropic/claude-sonnet-5.5",   isEnabled: true),
        ModelEntry(modelID: "openai/gpt-4o-mini",            isEnabled: true),
    ]

    /// Model IDs OpenRouter no longer serves, mapped to their replacements.
    static let retiredModelReplacements: [String: String] = [
        "anthropic/claude-3.5-sonnet": "anthropic/claude-sonnet-5.5",
    ]

    /// Load model entries from UserDefaults, falling back to defaults.
    /// Retired model IDs in a saved configuration are swapped for their replacements.
    static func loadModelEntries() -> [ModelEntry] {
        if let data = UserDefaults.standard.data(forKey: modelConfigKey),
           let entries = try? JSONDecoder().decode([ModelEntry].self, from: data),
           !entries.isEmpty {
            return entries.map { entry in
                var entry = entry
                if let replacement = retiredModelReplacements[entry.modelID] {
                    entry.modelID = replacement
                }
                return entry
            }
        }
        return defaultModelEntries
    }

    /// Active model chain: only enabled, non-empty model IDs, in order.
    static var activeModelChain: [String] {
        let enabled = loadModelEntries()
            .filter { $0.isEnabled && !$0.modelID.isEmpty }
            .map(\.modelID)
        return enabled.isEmpty ? defaultModelEntries.map(\.modelID) : enabled
    }

    static let requestTimeout: TimeInterval = 15
    static let resourceTimeout: TimeInterval = 20
    static let maxResponseTokens = 512
    static let llmTemperature = 0.1

    static let ocrConfidenceThreshold: Float = 0.8
    static let minimumSelectionSize: CGFloat = 10
    static let minimumConfidence: Double = 0.3

    static let keychainService = "dev.iris.openrouter"
    static let keychainAccount = "api-key"

    static let defaultPrompt = """
        You are an expert in Italian public law (diritto pubblico).
        The following text is an MCQ captured via OCR. TYPOS MAY EXIST.

        IMPORTANT: If the text below is NOT a valid multiple-choice question with options A, B, C, D, respond ONLY with:
        {"answer": "NONE", "confidence": 0}

        PHASE 1: Reason step-by-step. Analyze the question, evaluate each option (A, B, C, D), and identify the legally correct answer. Limit this reasoning to 3-5 concise sentences.

        PHASE 2: Provide the final result on the VERY LAST LINE of your response as a valid JSON object.

        JSON format: {"answer": "X", "confidence": 0.95}
        (where X is A, B, C, or D)

        --- OCR TEXT ---
        {OCR_TEXT}
        --- END ---
        """
}
