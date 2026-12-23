import Foundation

/// Flat, immutable snapshot of the visible layout. Ties retain the user's grid order.
struct LauncherSearchIndex: Sendable {
    private let entries: [Entry]

    @concurrent static func prepare(pages: [Page], reusing previous: Self? = nil) async -> Self {
        Self(pages: pages, reusing: previous)
    }

    init(pages: [Page], reusing previous: Self? = nil) {
        // Reordering a grid should not run transliteration again for every app.
        let cached = Dictionary(uniqueKeysWithValues: (previous?.entries ?? []).map { ($0.item.id, $0) })
        var entries: [Entry] = []
        var seen = Set<String>()
        func append(_ item: GridItem) {
            guard !item.isVacant, seen.insert(item.id).inserted else { return }
            if let entry = cached[item.id], entry.item == item {
                entries.append(entry)
            } else {
                entries.append(Entry(item))
            }
        }
        for page in pages {
            for item in page.items {
                if Task.isCancelled { break }
                append(item)
                // A matching folder must not mask an equally relevant child.
                for child in item.folder?.children ?? [] { append(.app(child)) }
            }
        }
        self.entries = entries
    }

    func results(for text: String) -> [GridItem] {
        let query = Query(text)
        guard !query.key.isEmpty else { return [] }
        return entries.compactMap { entry -> (item: GridItem, rank: Int)? in
            guard let rank = entry.rank(for: query) else { return nil }
            return (entry.item, rank)
        }.sorted { $0.rank < $1.rank }.map(\.item)
    }

    private struct Entry: Sendable {
        let item: GridItem
        let names: [Name]
        let identifier: String
        let identifierSuffix: Substring

        init(_ item: GridItem) {
            self.item = item
            var seen = Set<String>()
            names = ([item.displayName] + (item.app?.aliases ?? [])).compactMap { value in
                let key = SearchText.compact(SearchText.simplified(value))
                guard !key.isEmpty, seen.insert(key).inserted else { return nil }
                return Name(value, key: key)
            }
            identifier = item.app?.bundleIdentifier.lowercased() ?? ""
            identifierSuffix = identifier.split(separator: ".").last ?? ""
        }

        func rank(for query: Query) -> Int? {
            var best: Int?
            for (index, name) in names.enumerated() {
                if let rank = name.rank(for: query.key, length: query.length) {
                    let score = rank * 2 + (index == 0 ? 0 : 1)
                    if score == 0 { return 0 }
                    best = min(best ?? score, score)
                }
            }
            if let best { return best }
            if query.terms.count > 1, query.terms.allSatisfy({ term in
                names.contains { $0.key.contains(term) || $0.latin.contains(term) || $0.initials.contains(term) }
            }) { return 16 }
            // Avoid matching nearly every app through "com" or "com.apple".
            if query.hasDot, identifier.contains(query.raw) { return 18 }
            if query.length >= 3, identifierSuffix.contains(query.key) {
                return 19
            }
            return nil
        }
    }

    private struct Query {
        let raw: String
        let key: String
        let terms: [String]
        let length: Int
        let hasDot: Bool

        init(_ text: String) {
            raw = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let simplified = SearchText.simplified(text)
            key = SearchText.compact(simplified)
            terms = SearchText.words(simplified)
            length = key.count
            hasDot = raw.contains(".")
        }
    }

    private struct Name: Sendable {
        let key: String
        let latin: String
        let initials: String
        let words: [String]

        init(_ value: String, key: String) {
            self.key = key
            var source = value
            if value.utf8.contains(where: { $0 >= 128 }) {
                // Foundation transliterates these polyphonic words character by character.
                source = SearchText.simplified(value)
                    .replacingOccurrences(of: "音乐", with: " yin yue ")
                    .replacingOccurrences(of: "银行", with: " yin hang ")
                source = source.applyingTransform(.toLatin, reverse: false) ?? source
            }
            words = SearchText.words(source)
            latin = words.joined()
            initials = words.count > 1 ? String(words.compactMap(\.first)) : ""
        }

        func rank(for query: String, length: Int) -> Int? {
            if key == query { return 0 }
            if latin == query { return 1 }
            if initials == query { return 2 }
            if key.hasPrefix(query) { return 3 }
            if latin.hasPrefix(query) { return 4 }
            if key.contains(query) { return 5 }
            if latin.contains(query) { return 6 }
            if length >= 2, initials.contains(query) || matchesAbbreviation(query) { return 7 }
            return nil
        }

        // Combine whole syllables/words with initials, e.g. "wei x" or "v s code".
        private func matchesAbbreviation(_ query: String) -> Bool {
            guard words.count > 1, words.first?.first == query.first else { return false }
            var remaining = query[...]
            for word in words {
                guard word.first == remaining.first else { return false }
                if word.hasPrefix(remaining) { return true }
                remaining = remaining.dropFirst(remaining.hasPrefix(word) ? word.count : 1)
            }
            return remaining.isEmpty
        }
    }
}

private enum SearchText {
    static func simplified(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { $0.properties.isIdeographic }) else { return text }
        return text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
    }

    static func compact(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .filter { !$0.isWhitespace && !$0.isPunctuation }
    }

    static func words(_ text: String) -> [String] {
        var result: [String] = []
        var word = ""
        func flush() {
            let key = compact(word)
            if !key.isEmpty { result.append(key) }
            word = ""
        }
        for c in text {
            if !c.isLetter && !c.isNumber {
                if !word.isEmpty { flush() }
                continue
            }
            if let last = word.last,
               (last.isLowercase && c.isUppercase) || last.isNumber != c.isNumber ||
                last.unicodeScalars.first?.properties.isIdeographic != c.unicodeScalars.first?.properties.isIdeographic {
                flush()
            }
            word.append(c)
        }
        if !word.isEmpty { flush() }
        return result
    }
}
