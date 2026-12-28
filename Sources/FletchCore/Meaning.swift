import NaturalLanguage

/// Tells how close words are, with the list that comes with macOS. It works without a connection.
@MainActor
public enum Meaning {
    private static let embedding = NLEmbedding.wordEmbedding(for: .english)
    private static let tagger = NLTagger(tagSchemes: [.lexicalClass])
    private static var known: [String: [String]] = [:]

    /// From 0 for the same word up to 1. Nil if nothing in the text is close.
    public static func distance(from word: String, to text: String) -> Double? {
        nouns(in: text).compactMap { embedding?.distance(between: word, and: $0) }.min().flatMap { $0 < 1 ? $0 : nil }
    }

    /// Words like “little” or “going” are close to everything.
    private static func nouns(in text: String) -> [String] {
        if let nouns = known[text] { return nouns }
        tagger.string = text
        let tags = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitPunctuation, .omitWhitespace])
        let nouns = tags.filter { $0.0 == .noun }.map { text[$0.1].lowercased() }
        known[text] = nouns
        return nouns
    }
}
