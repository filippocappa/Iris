import Foundation

nonisolated enum AppConstants {
    static let openRouterEndpoint = URL(
        string: "https://openrouter.ai/api/v1/chat/completions"
    )!

    /// Model fallback chain. Ordered by latency (fastest first).
    static let modelFallbackChain: [String] = [
        "google/gemini-3-flash-preview",
        "anthropic/claude-3.5-sonnet",
        "openai/gpt-4o-mini",
    ]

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
