import SwiftUI

/// Picks a passage without typing: a menu of books, then grids of chapters and verses. The reference stays the one
/// thing that says what is picked: the menus read it and write it, so typing and picking can be mixed.
struct ReferencePicker: View {
    let bible: Bible
    @Binding var reference: String

    private var pick: BiblePick? { BiblePick(reference, in: bible) }

    var body: some View {
        let p = pick
        HStack(spacing: 8) {
            Menu {
                Menu("Old Testament") { books(0..<39) }
                Menu("New Testament") { books(39..<66) }
            } label: {
                if let p { Text(verbatim: bible.books[p.book].name) } else { Text("Book") }
            }
            .fixedSize()
            NumberGridButton(title: tr("Chapter"), value: p?.chapter, range: 1...(p.map { bible.books[$0.book].chapters.count } ?? 1)) { c in
                if let p { set(BiblePick(book: p.book, chapter: c)) }
            }
            .disabled(p == nil)
            NumberGridButton(title: tr("From verse"), value: p?.from, range: 1...(p?.verseCount(bible) ?? 1),
                             whole: p.map { p in { set(BiblePick(book: p.book, chapter: p.chapter)) } }) { v in
                if let p { set(BiblePick(book: p.book, chapter: p.chapter, from: v, to: p.to.flatMap { $0 > v ? $0 : nil })) }
            }
            .disabled(p == nil)
            NumberGridButton(title: tr("To verse"), value: p?.to, range: (p?.from ?? 1)...(p?.verseCount(bible) ?? 1)) { v in
                if let p, let from = p.from { set(BiblePick(book: p.book, chapter: p.chapter, from: from, to: v)) }
            }
            .disabled(p?.from == nil)
            Spacer(minLength: 0)
        }
        .font(Signal.bodySm)
    }

    private func books(_ range: Range<Int>) -> some View {
        ForEach(Array(range.clamped(to: bible.books.indices)), id: \.self) { i in
            Button { set(BiblePick(book: i, chapter: 1)) } label: {
                Text(verbatim: bible.isHan ? "\(bible.books[i].name)（\(Bible.chineseShortName(i))）" : bible.books[i].name)
            }
        }
    }

    private func set(_ p: BiblePick) { reference = p.replacingLast(in: reference, bible) }
}

/// What the menus show: the last passage of a reference, when it lies within one chapter.
struct BiblePick: Equatable {
    var book: Int
    var chapter: Int
    /// Nil for the whole chapter.
    var from: Int?
    var to: Int?

    init(book: Int, chapter: Int, from: Int? = nil, to: Int? = nil) {
        self.book = book; self.chapter = chapter; self.from = from; self.to = to
    }

    init?(_ reference: String, in bible: Bible) {
        guard !Self.split(reference).last.trimmingCharacters(in: .whitespaces).isEmpty,
              let verses = (try? bible.passages(reference))?.last?.verses, let a = verses.first, let z = verses.last,
              a.chapter == z.chapter else { return nil }
        self.init(book: a.book, chapter: a.chapter)
        if a.verse == 1, z.verse == verseCount(bible) { return }
        from = a.verse; to = z.verse
    }

    func verseCount(_ bible: Bible) -> Int { bible.books[book].chapters[chapter - 1].count }

    func text(_ bible: Bible) -> String {
        let b = bible.books[book]
        if let from { return "\(b.name) \(chapter):\(from)" + (to.map { $0 > from ? "-\($0)" : "" } ?? "") }
        // "Jude 1" is a verse, so a one-chapter book's chapter is written out.
        return b.chapters.count == 1 ? "\(b.name) 1:1-\(verseCount(bible))" : "\(b.name) \(chapter)"
    }

    /// The passages before the last stay. After a semicolon or comma at the end, this is a passage more.
    func replacingLast(in reference: String, _ bible: Bible) -> String {
        let before = Self.split(reference).before
        return before.isEmpty ? text(bible) : before + " " + text(bible)
    }

    private static func split(_ s: String) -> (before: String, last: String) {
        guard let r = s.rangeOfCharacter(from: Bible.separators, options: .backwards) else { return ("", s) }
        return (String(s[..<r.upperBound]), String(s[r.upperBound...]))
    }
}

/// A button that shows a number and opens a grid of them.
struct NumberGridButton: View {
    let title: String
    let value: Int?
    let range: ClosedRange<Int>
    /// Offers "Whole chapter" above the numbers.
    var whole: (() -> Void)?
    let pick: (Int) -> Void
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 5) {
                Text(verbatim: title).foregroundStyle(Signal.inkMuted)
                if let value { Text(verbatim: "\(value)") } else if whole != nil { Text("All") }
                Image(systemName: "chevron.down").font(.system(size: 9)).foregroundStyle(Signal.inkSubtle)
            }
        }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            NumberGrid(value: value, range: range, whole: whole.map { w in { open = false; w() } }) { open = false; pick($0) }
        }
    }
}

struct NumberGrid: View {
    let value: Int?
    let range: ClosedRange<Int>
    var whole: (() -> Void)?
    let pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let whole { Button("Whole chapter", action: whole) }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 4), count: 10), spacing: 4) {
                    ForEach(Array(range), id: \.self) { n in
                        Button { pick(n) } label: {
                            Text(verbatim: "\(n)").font(Signal.sans(13)).frame(width: 34, height: 28)
                                .background(RoundedRectangle(cornerRadius: 5).fill(n == value ? Signal.accent.opacity(0.35) : Signal.surfaceSunken))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(width: 380, height: min(320, CGFloat((range.count + 9) / 10) * 32))
        }
        .padding(12)
    }
}
