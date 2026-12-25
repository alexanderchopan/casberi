import Foundation
import NaturalLanguage
import SwiftData

/// On-device semantic term expansion (2026-07-10) — Apple's word embedding
/// widens retrieval so "car stuff" can reach "vehicle"/"automobile" titles
/// without word overlap. Neighbors only (no per-thing vector math): cheap,
/// deterministic, fully on-device. Expanded matches score BELOW exact ones.
enum SemanticExpand {
    private static let embedding = NLEmbedding.wordEmbedding(for: .english)

    /// How near a neighbour must be to stand in for a query word.
    ///
    /// MEASURED 2026-08-06 (an amendment), and the reason the sweep
    /// exists: at the original 1.0 this was the last source of "general
    /// answers", and by a wide margin — over a real corpus "roman empire"
    /// answered with a story about Ukraine and "knitting patterns" with one
    /// about Spotify, neither sharing a single word with the query. NLEmbedding
    /// returns eight neighbours no matter how far away they are, and at 1.0
    /// every one of them counted; "car" → "vehicle" is close, "roman" →
    /// "russian" is not, and only the distance tells them apart.
    ///
    /// `-expandDistance <n>` overrides it in DEBUG so a sweep can compare
    /// cutoffs on one corpus in a single run.
    static var maxDistance: Double {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "expandDistance")
        if override > 0 { return override }
        #endif
        return 0.82
    }

    static func expand(_ terms: [String]) -> Set<String> {
        guard let embedding else { return [] }
        let limit = maxDistance
        var out: Set<String> = []
        for term in terms {
            // Under `EmbeddingIndex.serialized` for the reason recorded on
            // `EmbeddingIndex.inferenceQueue`: `NLEmbedding` is not safe to
            // call from two threads at once, and builds 280/281 died of
            // exactly that. This is a DIFFERENT model object (words, not
            // sentences), but the crashing stacks bottomed out in
            // `fillWordVectors`, which the word and sentence embeddings SHARE
            // — so a per-object gate would leave this cross-object pair
            // (neighbours here against a sentence `vector` on the sweep) wide
            // open. One gate for every model.
            let near = EmbeddingIndex.serialized { embedding.neighbors(for: term, maximumCount: 8) }
            for (word, distance) in near where distance < limit {
                out.insert(word.lowercased())
            }
        }
        out.subtract(terms)
        return out
    }
}
