import Foundation
import UIKit
import Vision

struct ProofValidationResult {
    let isValid: Bool
    let message: String
    let recognizedText: String
}

struct ProofValidator {
    func validate(imageData: Data) async -> ProofValidationResult {
        guard let image = UIImage(data: imageData), let cgImage = image.cgImage else {
            return ProofValidationResult(
                isValid: false,
                message: "That image could not be read. Try another photo.",
                recognizedText: ""
            )
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["en_GB", "en_US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        do {
            try handler.perform([request])
        } catch {
            return ProofValidationResult(
                isValid: false,
                message: "The proof could not be checked. Try a clearer photo.",
                recognizedText: ""
            )
        }

        let candidates = (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first
        }

        let recognizedText = candidates
            .map(\.string)
            .joined(separator: " ")

        let averageConfidence = candidates.isEmpty
            ? 0
            : candidates.map(\.confidence).reduce(0, +) / Float(candidates.count)

        return Self.evaluate(
            recognizedText: recognizedText,
            candidateCount: candidates.count,
            averageConfidence: averageConfidence
        )
    }

    static func evaluate(
        recognizedText: String,
        candidateCount: Int,
        averageConfidence: Float
    ) -> ProofValidationResult {
        let wordCount = recognizedText
            .split { !$0.isLetter && !$0.isNumber }
            .count

        let lowercasedText = recognizedText.lowercased()
        let studyKeywords = [
            "study", "notes", "homework", "assignment", "revision", "essay",
            "math", "biology", "chemistry", "physics", "history", "english",
            "question", "answer", "chapter", "theory", "equation", "definition",
            "summary", "worksheet", "lecture", "exam", "practice"
        ]
        let keywordMatches = studyKeywords.filter { lowercasedText.contains($0) }.count

        let hasEnoughText = wordCount >= 8 && candidateCount >= 2 && averageConfidence >= 0.35
        let hasStudySignals = keywordMatches >= 1 && wordCount >= 4
        let isValid = hasEnoughText || hasStudySignals

        if isValid {
            return ProofValidationResult(
                isValid: true,
                message: "Proof accepted. Recognized enough study-related work.",
                recognizedText: recognizedText
            )
        }

        return ProofValidationResult(
            isValid: false,
            message: "This does not look like enough study work yet. Submit a clearer photo of notes, textbook pages, worksheets, or written answers.",
            recognizedText: recognizedText
        )
    }
}
