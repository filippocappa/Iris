import Foundation

enum IrisError: LocalizedError, Sendable {
    case noScreen
    case noDisplay
    case captureCancel
    case captureFailed(underlying: String)
    case ocrNoResults
    case noAPIKey
    case keychainError(status: OSStatus)
    case apiError(statusCode: Int)
    case parseError
    case allModelsFailed

    var errorDescription: String? {
        switch self {
        case .noScreen:
            return "No screen available for capture"
        case .noDisplay:
            return "Could not find matching display in ScreenCaptureKit"
        case .captureCancel:
            return "Capture cancelled by user"
        case .captureFailed(let msg):
            return "Screen capture failed: \(msg)"
        case .ocrNoResults:
            return "OCR produced no text results"
        case .noAPIKey:
            return "OpenRouter API key not configured"
        case .keychainError(let status):
            return "Keychain error: OSStatus \(status)"
        case .apiError(let code):
            return "API request failed with HTTP \(code)"
        case .parseError:
            return "Could not parse LLM response"
        case .allModelsFailed:
            return "All models in the fallback chain failed"
        }
    }
}
