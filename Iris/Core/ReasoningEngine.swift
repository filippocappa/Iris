import Foundation

actor ReasoningEngine {

    private let apiKey: String
    private let session: URLSession

    init(apiKey: String) {
        self.apiKey = apiKey

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = AppConstants.requestTimeout
        config.timeoutIntervalForResource = AppConstants.resourceTimeout
        self.session = URLSession(configuration: config)
    }

    func reason(rawText: String) async throws -> ReasoningResponse {
        let prompt = buildPrompt(from: rawText)
        var lastError: Error = IrisError.allModelsFailed

        for model in AppConstants.activeModelChain {
            do {
                return try await callModel(prompt: prompt, model: model)
            } catch {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    // MARK: - Prompt Construction (Two-Phase CoT)

    private func buildPrompt(from rawText: String) -> String {
        let customPrompt = UserDefaults.standard.string(forKey: "customPrompt") ?? AppConstants.defaultPrompt
        return customPrompt.replacingOccurrences(of: "{OCR_TEXT}", with: rawText)
    }

    // MARK: - API Call (Same as before)
    
    private func callModel(prompt: String, model: String) async throws -> ReasoningResponse {
        var request = URLRequest(url: AppConstants.openRouterEndpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://github.com/filippocappa/Iris", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("Iris", forHTTPHeaderField: "X-Title")

        let requestBody: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": prompt]],
            "max_tokens": AppConstants.maxResponseTokens,
            "temperature": AppConstants.llmTemperature,
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        let (data, urlResponse) = try await session.data(for: request)

        guard let httpResponse = urlResponse as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw IrisError.apiError(statusCode: (urlResponse as? HTTPURLResponse)?.statusCode ?? 0)
        }

        return try parseAPIResponse(data)
    }

    // MARK: - Response Parsing

    private func parseAPIResponse(_ data: Data) throws -> ReasoningResponse {
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let content = (choices.first?["message"] as? [String: Any])?["content"] as? String
        else {
            throw IrisError.parseError
        }

        // Clean content: strip markdown code fences that some models wrap JSON in
        let cleaned = content
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")

        // Strategy 1: Last-line JSON scan
        let lines = cleaned.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        for line in lines.reversed() {
            if let lineData = line.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
               let answer = parsed["answer"] as? String {

                // LLM explicitly said "not a question" — signal error, don't retry other models
                if answer.uppercased() == "NONE" {
                    print("[Iris] LLM says text is not a valid MCQ")
                    return ReasoningResponse(answer: "?", confidence: 0, rawContent: content)
                }

                if ["A", "B", "C", "D"].contains(answer.uppercased()),
                   let confidence = parsed["confidence"] as? Double,
                   confidence > 0 {
                    return ReasoningResponse(
                        answer: answer.uppercased(),
                        confidence: min(max(confidence, 0.0), 1.0),
                        rawContent: content
                    )
                }
            }
        }

        // Strategy 2: Regex fallback — find JSON block anywhere in the text
        // Supports both key orderings: answer/confidence and confidence/answer
        let patterns = [
            #"\{\s*"answer"\s*:\s*"([A-Da-d])"\s*,\s*"confidence"\s*:\s*([0-9.]+)\s*\}"#,
            #"\{\s*"confidence"\s*:\s*([0-9.]+)\s*,\s*"answer"\s*:\s*"([A-Da-d])"\s*\}"#,
        ]

        for (i, pattern) in patterns.enumerated() {
            let regex = try? NSRegularExpression(pattern: pattern, options: [])
            if let match = regex?.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)) {
                let answerIdx = i == 0 ? 1 : 2
                let confIdx = i == 0 ? 2 : 1
                let answerRange = Range(match.range(at: answerIdx), in: cleaned)!
                let confidenceRange = Range(match.range(at: confIdx), in: cleaned)!
                let conf = Double(cleaned[confidenceRange]) ?? 0.0

                guard conf >= AppConstants.minimumConfidence else {
                    throw IrisError.parseError
                }

                return ReasoningResponse(
                    answer: String(cleaned[answerRange]).uppercased(),
                    confidence: conf,
                    rawContent: content
                )
            }
        }

        print("[Iris] PARSE FAILED — raw LLM content:\n\(content)")
        throw IrisError.parseError
    }
}
