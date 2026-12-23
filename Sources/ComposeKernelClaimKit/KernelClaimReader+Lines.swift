extension KernelClaimReader {
    /// The lines that state something, list markers dropped. Headings, blockquotes and table rows state nothing.
    static func readable(_ lines: [String]) -> [String] {
        lines.compactMap { line in
            let trimmed = line.trimmed
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(">") || trimmed.hasPrefix("|") {
                return nil
            }
            return withoutMarker(line)
        }
    }

    /// `- item`, `* item`, `1. item`: the item's text.
    static func withoutMarker(_ line: String) -> String {
        let trimmed = line.trimmed
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) { return String(trimmed.dropFirst(2)) }
        if let dot = trimmed.firstIndex(of: "."), dot != trimmed.startIndex,
           trimmed[..<dot].allSatisfy(\.isNumber), trimmed[dot...].hasPrefix(". ") {
            return String(trimmed[trimmed.index(dot, offsetBy: 2)...])
        }
        return line
    }

    /// The sentence without quoted prose: a claim in quotes is someone else's. A sentence whose quotes do not pair
    /// up is kept whole.
    static func unquoted(_ sentence: String) -> String {
        var text = ""
        var inQuote = false
        for piece in Sentences.pieces(sentence) {
            if piece.isCode {
                if !inQuote { text += "`" + piece.text + "`" }
                continue
            }
            let characters = Array(piece.text)
            for (index, character) in characters.enumerated() {
                if isQuote(characters, at: index) {
                    inQuote.toggle()
                } else if !inQuote {
                    text.append(character)
                }
            }
        }
        return inQuote ? sentence : text
    }

    /// A double or curly quote; a straight single quote that opens after a space or closes before one.
    static func isQuote(_ characters: [Character], at index: Int) -> Bool {
        let character = characters[index]
        if "\"\u{201C}\u{201D}\u{2018}\u{2019}".contains(character) {
            return character != "\u{2019}" || !Words.isWord(index + 1 < characters.count ? characters[index + 1] : nil)
        }
        guard character == "'" else { return false }
        let before = index > 0 ? characters[index - 1] : nil
        let after = index + 1 < characters.count ? characters[index + 1] : nil
        return Words.isWord(before) != Words.isWord(after)
    }
}
