import SwiftUI

/// Very long texts drawn as several stacked `Text` views.
///
/// On a real device one SwiftUI `Text` holding thousands of characters (a full hadith such as «حديث الإفك», 11k
/// characters) is shaped badly by Core Text: Arabic letters come out disconnected and lines read backwards. So a text
/// longer than `limit` characters is cut into pieces of at most ~`limit` characters at natural places — after a line
/// break, else after a sentence / clause end («. » «، » «؛ » «: », a closing quote), else after a space — never inside a
/// word, and nothing is added, removed or changed: the pieces joined give back the original exactly, attributes
/// included (the attributed string itself is sliced, so a coloured run that crosses a cut keeps its colour).
enum LongText {
    /// Longest piece, in characters (grapheme clusters: a letter and its harakat are one).
    static let limit = 700

    /// Character offsets of the cuts (each piece ends just before the next offset); empty when no cut is needed.
    static func cuts(_ chars: [Character], limit: Int = limit) -> [Int] {
        var out: [Int] = []
        var pos = 0
        let n = chars.count
        let enders: Set<Character> = [".", "،", "؛", ":", "!", "?", "؟", "»", "\"", "”", ")", "]", "﴾", "-", "—"]
        while n - pos > limit {
            let hi = pos + limit            // a cut at k makes the piece chars[pos..<k]
            let lo = pos + limit / 3        // do not make tiny pieces when a better place is a little further back
            func last(from: Int, _ ok: (Int) -> Bool) -> Int? {
                var k = hi
                while k > from { if ok(k) { return k }; k -= 1 }
                return nil
            }
            let afterBreak: (Int) -> Bool = { k in chars[k - 1].isNewline }
            let afterSentence: (Int) -> Bool = { k in
                k >= 2 && chars[k - 1].isWhitespace && !chars[k - 1].isNewline && enders.contains(chars[k - 2])
            }
            let afterSpace: (Int) -> Bool = { k in chars[k - 1].isWhitespace }
            var cut = last(from: lo, afterBreak) ?? last(from: lo, afterSentence) ?? last(from: pos, afterSpace)
            if cut == nil {
                // one «word» longer than the limit: end the piece at the next space (or not at all)
                var k = hi
                while k < n, !chars[k - 1].isWhitespace { k += 1 }
                cut = k < n ? k : nil
            }
            guard let c = cut, c > pos, c < n else { break }
            out.append(c)
            pos = c
        }
        return out
    }

    /// The pieces of `text`; a short text is one piece.
    static func split(_ text: AttributedString, limit: Int = limit) -> [AttributedString] {
        // A short text is one piece and never reaches the character view (UTF-16 length ≥ character count).
        guard NSAttributedString(text).length > limit else { return [text] }
        // Walk the characters one index at a time and keep each index. `Array(text.characters)` crashed on iOS 17
        // (TestFlight reports 2026-12-06: a trap inside the copy, because the view's `count` and its iteration can
        // disagree when a coloured run starts at a combining mark); here every cut uses an index that was really visited.
        let view = text.characters
        var chars: [Character] = []
        var idx: [AttributedString.Index] = []
        var i = view.startIndex
        while i < view.endIndex {
            chars.append(view[i])
            idx.append(i)
            i = view.index(after: i)
        }
        let offsets = cuts(chars, limit: limit)
        guard !offsets.isEmpty else { return [text] }
        var pieces: [AttributedString] = []
        var start = text.startIndex
        for o in offsets + [chars.count] {
            let end = o < idx.count ? idx[o] : text.endIndex
            guard start < end else { continue }
            pieces.append(AttributedString(text[start..<end]))
            start = end
        }
        // What is drawn must be the text exactly: the same characters, each in the same colour. (Comparing the attributed
        // strings themselves fails on iOS 17 though nothing differs on screen: the run structure of a re-joined
        // string is not always identical — caught by the tests on an iOS 17 iPad, 2026-12-10.)
        assert(pieces.map { String($0.characters) }.joined() == String(text.characters), "LongText: the characters must come back exactly")
        assert(colours(pieces.reduce(into: AttributedString(), { $0 += $1 })) == colours(text), "LongText: the colours must come back exactly")
        return pieces
    }

    /// The text as (characters, colour) runs — what the reader sees; used to check that cutting changed nothing.
    static func colours(_ text: AttributedString) -> [String] {
        var out: [String] = []
        for run in text.runs {
            let colour = run[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self].map { "\($0)" } ?? "-"
            let chars = String(text[run.range].characters)
            if let last = out.last, last.hasPrefix(colour + "|") { out[out.count - 1] += chars } else { out.append(colour + "|" + chars) }
        }
        return out
    }

    /// The piece as drawn: the stack already starts a new line after it, so one line break that ends it is not drawn
    /// twice (a blank line in the text, «\n\n», stays a blank line).
    static func drawn(_ piece: AttributedString) -> AttributedString {
        guard let lastChar = piece.characters.last, lastChar.isNewline else { return piece }
        let end = piece.characters.index(before: piece.endIndex)
        return AttributedString(piece[piece.startIndex..<end])
    }
}

/// `Text(text)` for texts of any length: one `Text` when short, stacked pieces (see `LongText`) when long.
/// Font, colour, line spacing, alignment and text selection come from the modifiers applied to it, as on a `Text`;
/// `spacing` should be the line spacing so the gap between pieces looks like the gap between lines.
/// `lineLimit` (a folded card) shows the first piece only, limited to that many lines.
/// `anchor` gives each piece the scroll id "<anchor>-<i>".
struct LongTextView: View {
    let text: AttributedString
    var spacing: CGFloat = 0
    var lineLimit: Int? = nil
    var anchor: String? = nil

    init(_ text: AttributedString, spacing: CGFloat = 0, lineLimit: Int? = nil, anchor: String? = nil) {
        self.text = text
        self.spacing = spacing
        self.lineLimit = lineLimit
        self.anchor = anchor
    }

    init(_ text: String, spacing: CGFloat = 0, lineLimit: Int? = nil, anchor: String? = nil) {
        self.init(AttributedString(text), spacing: spacing, lineLimit: lineLimit, anchor: anchor)
    }

    var body: some View {
        let pieces = LongText.split(text)
        if pieces.count == 1 {
            Text(text).lineLimit(lineLimit)
        } else if let lineLimit {
            Text(LongText.drawn(pieces[0])).lineLimit(lineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(pieces.indices, id: \.self) { i in
                    Text(LongText.drawn(pieces[i]))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(anchor.map { "\($0)-\(i)" } ?? "\(i)")
                }
            }
        }
    }
}
