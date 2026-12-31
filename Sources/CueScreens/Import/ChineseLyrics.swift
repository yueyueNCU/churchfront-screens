import Foundation

/// What lyrics written in Chinese need beside `LyricParser` and `TextImport`: section names, numbered verses and
/// the Big5 encoding of older text files.
enum ChineseLyrics {
    /// Section names, and the English kind each one is (which gives its color).
    private static let names: [(name: String, kind: String)] = [
        ("主歌", "Verse"), ("前副歌", "Pre-Chorus"), ("導歌", "Pre-Chorus"), ("副歌", "Chorus"), ("橋段", "Bridge"),
        ("前奏", "Intro"), ("間奏", "Interlude"), ("尾奏", "Outro"), ("尾聲", "Ending"), ("結尾", "Ending"),
    ]

    /// The kind of section a name is: 副歌, 主歌 2, 主歌二, 副歌 x2, 第一節. Nil when the whole of it isn't a section
    /// name, so a lyric with one of these words in it stays a lyric.
    static func kind(_ name: String) -> String? {
        let t = name.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("第"), let last = t.last, "節段".contains(last) {
            let number = t.dropFirst().dropLast().filter { $0 != " " }
            return !number.isEmpty && number.allSatisfy(\.isNumber) ? "Verse" : nil
        }
        for n in names where t.hasPrefix(n.name) {
            return t.dropFirst(n.name.count).allSatisfy({ $0.isNumber || " xX×".contains($0) }) ? n.kind : nil
        }
        return nil
    }

    /// A line that starts with a verse number, "1." or "1、": the number, and the words after it, if any.
    /// "3.16" and "1999." aren't verse numbers.
    static func numbered(_ line: String) -> (number: Int, words: String)? {
        let digits = line.prefix { $0.wholeNumberValue != nil && "0123456789０１２３４５６７８９".contains($0) }
        guard (1...2).contains(digits.count) else { return nil }
        let number = digits.reduce(0) { $0 * 10 + ($1.wholeNumberValue ?? 0) }
        let rest = line.dropFirst(digits.count)
        guard number > 0, let mark = rest.first, ".．、".contains(mark) else { return nil }
        let words = rest.dropFirst()
        if let next = words.first, next.isNumber || next == mark { return nil }
        return (number, words.trimmingCharacters(in: .whitespaces))
    }

    /// Text in Big5, as older Chinese Windows files are; nil when it isn't. Some Western text also decodes as Big5, an
    /// accented letter taking the one after it. Those characters stand alone among Latin letters, where Chinese
    /// ones come in runs, so most must have another beside them.
    static func big5(_ data: Data) -> String? {
        for e in [CFStringEncodings.dosChineseTrad, .big5_HKSCS_1999] {
            let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(e.rawValue)))
            guard let s = String(data: data, encoding: encoding) else { continue }
            let wide = s.unicodeScalars.map { $0.value >= 0x2E80 }
            let all = wide.indices.filter { wide[$0] }
            let inRuns = all.filter { ($0 > 0 && wide[$0 - 1]) || ($0 + 1 < wide.count && wide[$0 + 1]) }
            if !all.isEmpty, inRuns.count * 2 > all.count { return s }
        }
        return nil
    }
}
