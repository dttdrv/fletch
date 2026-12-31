import NaturalLanguage

/// Apple's word list works offline. Loading it and tagging the gallery can take longer than a keystroke.
public actor Meaning {
    public static let shared = Meaning()
    private lazy var embedding = NLEmbedding.wordEmbedding(for: .english)
    private lazy var tagger = NLTagger(tagSchemes: [.lexicalClass])
    private var known: [String: [String]] = [:]

    /// Indices of related entries, closest first. Ties keep their shelf order.
    public func matches(for word: String, in texts: [String]) -> [Int] {
        guard !Task.isCancelled, let embedding, embedding.contains(word) else { return [] }
        var distances: [String: Double] = [:]
        var matches: [(index: Int, distance: Double)] = []
        for (index, text) in texts.enumerated() {
            if Task.isCancelled { return [] }
            var closest = 1.0
            for noun in nouns(in: text) {
                let distance = distances[noun] ?? embedding.distance(between: word, and: noun)
                distances[noun] = distance
                closest = min(closest, distance)
            }
            if closest < 1 { matches.append((index, closest)) }
        }
        return matches.sorted { $0.distance < $1.distance }.map(\.index)
    }

    /// Words like “little” or “going” are close to everything.
    private func nouns(in text: String) -> [String] {
        if let nouns = known[text] { return nouns }
        tagger.string = text
        let tags = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitPunctuation, .omitWhitespace])
        let nouns = tags.filter { $0.0 == .noun }.map { text[$0.1].lowercased() }
        known[text] = nouns
        return nouns
    }
}
