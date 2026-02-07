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

        for model in AppConstants.modelFallbackChain {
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
        request.setValue("Iris/1.0", forHTTPHeaderField: "HTTP-Referer")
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

    // MARK: - Response Parsing (Last-Line Strategy)

    private func parseAPIResponse(_ data: Data) throws -> ReasoningResponse {
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let content = (choices.first?["message"] as? [String: Any])?["content"] as? String
        else {
            throw IrisError.parseError
        }

        // Strategy 1: Last-line JSON scan
        let lines = content.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        
        if let lastLine = lines.last,
           let lineData = lastLine.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
           let answer = parsed["answer"] as? String,
           ["A", "B", "C", "D"].contains(answer.uppercased()),
           let confidence = parsed["confidence"] as? Double,
           confidence > 0 {
            
            return ReasoningResponse(
                answer: answer.uppercased(),
                confidence: min(max(confidence, 0.0), 1.0),
                rawContent: content
            )
        }

        // Strategy 2: Regex fallback (Search for the JSON block anywhere if last-line fails)
        let pattern = #"\{"answer":\s*"([A-D])",\s*"confidence":\s*([0-9.]+)\}"#
        let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)

        if let match = regex?.firstMatch(in: content, range: NSRange(content.startIndex..., in: content)) {
            let answerRange = Range(match.range(at: 1), in: content)!
            let confidenceRange = Range(match.range(at: 2), in: content)!
            let conf = Double(content[confidenceRange]) ?? 0.0

            // Reject if confidence is too low (model is guessing / text wasn't a real question)
            guard conf >= AppConstants.minimumConfidence else {
                throw IrisError.parseError
            }

            return ReasoningResponse(
                answer: String(content[answerRange]).uppercased(),
                confidence: conf,
                rawContent: content
            )
        }

        throw IrisError.parseError
    }
}
