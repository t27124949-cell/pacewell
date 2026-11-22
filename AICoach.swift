import Foundation
import FoundationModels
import Observation

/// Uses Apple's on-device model, so your data never leaves the phone.
@MainActor
@Observable
final class AICoach {
    var isBusy = false
    var reply = ""

    /// nil when the model is ready, otherwise a plain-English reason.
    var availabilityMessage: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return "This iPhone doesn't support Apple Intelligence, so the AI coach is unavailable. Everything else in the app still works."
            case .appleIntelligenceNotEnabled:
                return "Turn on Apple Intelligence in Settings to use the AI coach."
            case .modelNotReady:
                return "The on-device AI model is still downloading. Try again in a little while."
            @unknown default:
                return "The on-device AI isn't available right now."
            }
        @unknown default:
            return "The on-device AI isn't available right now."
        }
    }

    func summarize(context: String) async {
        await run(prompt: "Write a short, friendly weekly summary of how I'm doing. Mention one win and one thing to improve. Use real numbers from the data.",
                  context: context)
    }

    func ask(_ question: String, context: String) async {
        await run(prompt: question, context: context)
    }

    /// One-off text for other features (daily tip). Returns nil if the model isn't available.
    func generate(prompt: String, context: String) async -> String? {
        guard availabilityMessage == nil else { return nil }
        let session = LanguageModelSession(instructions: """
            You are a friendly, concise walking coach inside a step counter app. \
            Use only the data provided. Don't give medical advice. Reply with plain text only.
            """)
        let response = try? await session.respond(to: "DATA:\n\(context)\n\nREQUEST: \(prompt)")
        let text = response?.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text?.isEmpty ?? true) ? nil : text
    }

    private func run(prompt: String, context: String) async {
        isBusy = true
        reply = ""
        defer { isBusy = false }
        let session = LanguageModelSession(instructions: """
            You are a friendly, concise walking coach inside a step counter app. \
            Answer using only the data provided. If the data doesn't contain the answer, say so. \
            Keep answers under 80 words. Don't give medical advice.
            """)
        do {
            let response = try await session.respond(to: "DATA:\n\(context)\n\nREQUEST: \(prompt)")
            reply = response.content
        } catch {
            reply = "Sorry, the coach couldn't answer that. \(error.localizedDescription)"
        }
    }
}
