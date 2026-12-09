import Foundation
import FoundationModels

@Generable
struct AIPicks {
    @Guide(description: "The three best outfits, best first", .count(3))
    var picks: [AIPick]
}

@Generable
struct AIPick {
    @Guide(description: "The outfit's number from the list")
    var outfit: Int
    @Guide(description: "One short, friendly sentence on why it works today, under 15 words")
    var reason: String
}

/// Apple's on-device model picks the best of the rule-made outfits and says why.
/// The rules still build every outfit, so the model can't invent an item or return half an outfit.
@MainActor
enum AIPicker {
    static var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    /// Nil when the model is unavailable or fails, so Today keeps the rules' picks.
    static func pick(from candidates: [[Item]], style: String, tempC: Double?,
                     count: Int = 3) async -> [(outfit: [Item], reason: String)]? {
        guard SystemLanguageModel.default.isAvailable, !candidates.isEmpty else { return nil }
        let list = candidates.enumerated().map { index, outfit in
            "\(index + 1). " + outfit.map(describe).joined(separator: "; ")
        }.joined(separator: "\n")
        let weather = tempC.map { "Today's high is \(Int($0.rounded())) °C." } ?? "The weather is unknown."
        let session = LanguageModelSession(instructions: """
            You are a friendly stylist. Choose the best outfits from a numbered list. \
            Prefer outfits whose colors work well together and that suit the weather and the style.
            """)
        let prompt = "Style: \(style). \(weather)\nOutfits:\n\(list)\nPick the \(count) best."
        // Any failure (model busy, still downloading, or the simulator) keeps the rules' picks.
        guard let picks = try? await session.respond(to: prompt, generating: AIPicks.self).content.picks
        else { return nil }
        return chosen(picks.map { ($0.outfit, $0.reason) }, from: candidates, count: count)
    }

    private static func describe(_ item: Item) -> String {
        "\(item.label) (\(item.categoryValue.title.lowercased()), \(ColorInfo.name(item.colorHex).lowercased()), "
            + "\(item.isNeutral ? "neutral" : "bold"), \(item.warmthValue.title.lowercased()) warmth)"
    }

    /// Keeps real, distinct outfit numbers (1-based), then tops up in the rules' order if the model gave too few.
    nonisolated static func chosen(_ picks: [(Int, String)], from candidates: [[Item]],
                                   count: Int) -> [(outfit: [Item], reason: String)] {
        var used: Set<Int> = []
        var result: [(outfit: [Item], reason: String)] = []
        for (number, reason) in picks where candidates.indices.contains(number - 1) && used.insert(number - 1).inserted {
            result.append((candidates[number - 1], reason))
        }
        for index in candidates.indices where !used.contains(index) {
            result.append((candidates[index], ""))
        }
        return Array(result.prefix(count))
    }
}
