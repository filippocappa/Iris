import Foundation

struct ReasoningResponse: Sendable {
    let answer: String
    let confidence: Double
    let rawContent: String
}
