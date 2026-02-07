import Vision

actor OCRManager {

    func recognizeText(in image: CGImage) throws -> String {
        let (fastText, fastConfidence) = try performOCR(on: image, level: .fast)

        if fastConfidence >= AppConstants.ocrConfidenceThreshold {
            return fastText
        }

        let (accurateText, _) = try performOCR(on: image, level: .accurate)
        return accurateText
    }

    private func performOCR(
        on image: CGImage,
        level: VNRequestTextRecognitionLevel
    ) throws -> (text: String, confidence: Float) {

        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = level
        request.recognitionLanguages = UserDefaults.standard.stringArray(forKey: "ocrLanguages") ?? ["it-IT", "en-US"]
        request.usesLanguageCorrection = (level == .accurate)

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        guard let observations = request.results, !observations.isEmpty else {
            throw IrisError.ocrNoResults
        }

        var lines: [String] = []
        var totalConfidence: Float = 0

        for observation in observations {
            guard let topCandidate = observation.topCandidates(1).first else {
                continue
            }
            lines.append(topCandidate.string)
            totalConfidence += topCandidate.confidence
        }

        guard !lines.isEmpty else {
            throw IrisError.ocrNoResults
        }

        let averageConfidence = totalConfidence / Float(lines.count)
        let fullText = lines.joined(separator: "\n")

        return (fullText, averageConfidence)
    }
}
