import Foundation

actor APIKeyValidator {

    enum ValidationResult: Sendable {
        case valid
        case unauthorized
        case forbidden
        case networkError(String)
        case unexpectedStatus(Int)
    }

    func validate(apiKey: String) async -> ValidationResult {
        var request = URLRequest(url: AppConstants.openRouterAuthKeyEndpoint)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("https://github.com/filippocappa/Iris", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("Iris", forHTTPHeaderField: "X-Title")
        request.timeoutInterval = 10

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .networkError("Invalid response")
            }
            print("[Iris] API key validation: HTTP \(http.statusCode)")
            switch http.statusCode {
            case 200: return .valid
            case 401: return .unauthorized
            case 403: return .forbidden
            default:  return .unexpectedStatus(http.statusCode)
            }
        } catch {
            print("[Iris] API key validation error: \(error.localizedDescription)")
            return .networkError(error.localizedDescription)
        }
    }
}
