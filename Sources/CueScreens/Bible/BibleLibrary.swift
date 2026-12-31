import Foundation

/// The translations there are: the built-in KJV, and those the church imported from files of its own. An imported one
/// is kept as JSON in the library's Bibles folder, laid out like Resources/Bibles/KJV.json: a name, an abbreviation
/// and the 66 books in order, each a list of chapters, each a list of verses. The app ships no copyrighted text.
@MainActor
enum BibleLibrary {
    private static let pickedKey = "bibleTranslation"
    private static let secondKey = "bibleSecondTranslation"
    private static var imported: [Bible]?

    static var folder: URL { Store.shared.root.appendingPathComponent("Bibles") }

    static var all: [Bible] {
        if imported == nil {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            var seen: Set = [Bible.kjv.abbreviation]
            imported = files.filter { $0.pathExtension.lowercased() == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .compactMap { try? BibleFile.read($0) }
                .filter { seen.insert($0.abbreviation).inserted }
        }
        return [Bible.kjv] + (imported ?? [])
    }

    static func named(_ abbreviation: String) -> Bible? {
        all.first { $0.abbreviation.caseInsensitiveCompare(abbreviation) == .orderedSame }
    }

    /// The translation picked on this Mac, or the KJV when it isn't in this library.
    static var current: Bible { UserDefaults.standard.string(forKey: pickedKey).flatMap(named) ?? .kjv }
    static func pick(_ abbreviation: String) { UserDefaults.standard.set(abbreviation, forKey: pickedKey) }

    /// The translation shown with it on the same slides, if one is picked.
    static var second: Bible? {
        UserDefaults.standard.string(forKey: secondKey).flatMap(named).flatMap { $0.abbreviation == current.abbreviation ? nil : $0 }
    }
    static func pickSecond(_ abbreviation: String?) { UserDefaults.standard.set(abbreviation, forKey: secondKey) }

    /// Checks a file, and keeps it in the library in the app's format. One with the same abbreviation is replaced.
    static func importFile(_ url: URL) throws -> Bible {
        guard !Store.readOnly else { throw Bible.Problem(message: tr("This library is open without saving.")) }
        let bible = try BibleFile.read(url)
        guard bible.abbreviation.caseInsensitiveCompare(Bible.kjv.abbreviation) != .orderedSame else {
            throw Bible.Problem(message: tr("The KJV is already built in."))
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = bible.abbreviation.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        try BibleFile.data(bible).write(to: folder.appendingPathComponent(name + ".json"), options: .atomic)
        imported = nil
        return bible
    }
}

/// Reads and writes translation files.
enum BibleFile {
    private struct File: Codable {
        struct Book: Codable { var name: String; var chapters: [[String]] }
        var translation: String; var abbreviation: String; var books: [Book]
    }

    static func data(_ b: Bible) throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.withoutEscapingSlashes]
        return try e.encode(File(translation: b.translation, abbreviation: b.abbreviation,
                                 books: b.books.map { .init(name: $0.name, chapters: $0.chapters) }))
    }

    /// The app's own JSON, or a table with a row for each verse.
    static func read(_ url: URL) throws -> Bible {
        let data = try Data(contentsOf: url)
        let bible: Bible
        if url.pathExtension.lowercased() == "json" {
            guard let f = try? JSONDecoder().decode(File.self, from: data) else {
                throw Bible.Problem(message: tr("It isn't a Bible in this app's format."))
            }
            bible = Bible(translation: f.translation, abbreviation: f.abbreviation, books: f.books.map { .init(name: $0.name, chapters: $0.chapters) })
        } else {
            bible = try table(String(decoding: data, as: UTF8.self), fileName: url.deletingPathExtension().lastPathComponent)
        }
        guard bible.books.count == 66, !bible.abbreviation.isEmpty,
              bible.books.allSatisfy({ !$0.chapters.isEmpty && $0.chapters.allSatisfy { !$0.isEmpty } }) else {
            throw Bible.Problem(message: tr("It doesn't have all 66 books."))
        }
        return bible
    }

    /// Tab separated, with a header naming at least book_number, book_name, chapter, verse and text: what the church's
    /// own converter writes (taiwanese-bible.tsv).
    static func table(_ text: String, fileName: String) throws -> Bible {
        let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "").split(whereSeparator: \.isNewline)
        let header = lines.first?.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) ?? []
        guard let bookAt = header.firstIndex(of: "book_number"), let nameAt = header.firstIndex(of: "book_name"),
              let chapterAt = header.firstIndex(of: "chapter"), let verseAt = header.firstIndex(of: "verse"),
              let textAt = header.firstIndex(of: "text") else {
            throw Bible.Problem(message: tr("Its first line has to name the columns book_number, book_name, chapter, verse and text."))
        }
        var books: [Bible.Book] = []
        for (n, line) in lines.enumerated().dropFirst() {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false)
            // Books, chapters and verses each count up from 1: a gap would put every later verse under a wrong number.
            guard f.count >= [bookAt, nameAt, chapterAt, verseAt, textAt].max()! + 1,
                  let b = Int(f[bookAt]), let c = Int(f[chapterAt]), let v = Int(f[verseAt]) else {
                throw Bible.Problem(message: tr("Line \(n + 1) can't be read."))
            }
            if b == books.count + 1 { books.append(.init(name: String(f[nameAt]), chapters: [])) }
            guard b == books.count, b > 0 else { throw Bible.Problem(message: tr("Line \(n + 1) is out of order.")) }
            if c == books[b - 1].chapters.count + 1 { books[b - 1].chapters.append([]) }
            guard c == books[b - 1].chapters.count, c > 0, v == books[b - 1].chapters[c - 1].count + 1 else {
                throw Bible.Problem(message: tr("Line \(n + 1) is out of order."))
            }
            books[b - 1].chapters[c - 1].append(String(f[textAt]).trimmingCharacters(in: .whitespaces))
        }
        let name = title(lines, fileName: fileName)
        if lines.dropFirst().first?.contains(hanlo) == true { books = books.map(tidyHanlo) }
        return Bible(translation: name.translation, abbreviation: name.abbreviation, books: books)
    }

    /// The Barclay Han-Lo text in its source addresses. Its public domain statement is at fhl.net/main/fhl/fhl8.html.
    private static let hanlo = "version=bklhl&"

    /// The Han-Lo tables leave a space where a romanized word became characters ("獨生的 子"), and "1)" where the first
    /// verse of a psalm starts after its title; neither is shown. A verse that is empty, or only "b" (its words are in
    /// the verse before, or it isn't in this translation), says that it has none of its own.
    private static func tidyHanlo(_ b: Bible.Book) -> Bible.Book {
        Bible.Book(name: b.name, chapters: b.chapters.map { $0.enumerated().map { i, v in
            if v.isEmpty || v == "b" { return "（本譯本此節沒有單獨的經文）" }
            var t = v.replacingOccurrences(of: #"(?<=\p{Han}) +(?=\p{Han})"#, with: "", options: .regularExpression)
            if i == 0, b.name == "詩篇", let r = t.range(of: #" *1\) *"#, options: .regularExpression) { t.replaceSubrange(r, with: " ") }
            return t
        } })
    }

    /// The editions the converter makes are told apart by the version in their source addresses; any other table
    /// goes by its file name. The Han-Lo text comes in three stages under one address and file name: as it was written,
    /// partly turned into characters, and nearly all characters. How many verses still have Latin letters tells which. The Barclay text comes with or without romanized readings in brackets, and both can be kept.
    private static func title(_ lines: [Substring], fileName: String) -> (translation: String, abbreviation: String) {
        let first = lines.dropFirst().first ?? ""
        if first.contains("version=ttvhl2021&") { return ("現代台語譯本2021版（漢字）", "現代台語2021") }
        if first.contains(hanlo) {
            let latin = Double(lines.dropFirst().filter { l in
                let f = l.split(separator: "\t", omittingEmptySubsequences: false)
                return f.count > 5 && f[5].unicodeScalars.contains { (0x41...0x5A).contains($0.value) || (0x61...0x7A).contains($0.value) }
            }.count) / Double(max(1, lines.count - 1))
            if latin > 0.7 { return ("巴克禮漢羅", "巴克禮漢羅") }
            if latin > 0.05 { return ("巴克禮漢字轉寫初稿（部分仍是羅馬字）", "巴克禮漢字初稿") }
            return ("巴克禮漢字版", "巴克禮")
        }
        if first.contains("version=tghg&") {
            let readings = lines.contains { $0.range(of: #"\(+[a-zâêîôûáéíóúàèìòùāēīōū]"#, options: .regularExpression) != nil }
            return readings ? ("巴克禮台漢本（含拼音）", "巴克禮台漢本（拼音）") : ("巴克禮台漢本", "巴克禮台漢本")
        }
        return (fileName, fileName)
    }
}

extension Bible {
    /// References to show as examples. They are in the translation's language, as its book names are, whatever
    /// language the app is in; both kinds can be typed in any translation.
    var examples: (long: String, short: String, verse: String, chapter: String) {
        isHan ? ("約 3:16；詩 23；林前 13:4-7", "約、詩、林前", "約 3:16", "詩 23")
              : ("John 3:16, Psalm 23, 1 Cor 13:4-7; Matthew 11:28-30", "jn, ps, 1 cor", "John 3:16", "Psalm 23")
    }

    /// A verse that only says where its words are ("joined to the verse before", "not in this translation").
    static func isNote(_ text: String) -> Bool {
        text.isEmpty || text.hasSuffix("）") && (text.hasPrefix("（併入") || text.hasPrefix("（本譯本"))
    }

    /// The books' usual Chinese names and short forms, in order.
    private static let chineseBooks: [[String]] = """
        創世記 創|出埃及記 出|利未記 利|民數記 民|申命記 申|約書亞記 書|士師記 士|路得記 得|撒母耳記上 撒上|撒母耳記下 撒下|\
        列王紀上 王上 列王記上|列王紀下 王下 列王記下|歷代志上 代上 歷代誌上|歷代志下 代下 歷代誌下|以斯拉記 拉|尼希米記 尼|以斯帖記 斯|約伯記 伯|詩篇 詩|箴言 箴|\
        傳道書 傳|雅歌 歌|以賽亞書 賽|耶利米書 耶|耶利米哀歌 哀|以西結書 結|但以理書 但|何西阿書 何|約珥書 珥|阿摩司書 摩|\
        俄巴底亞書 俄|約拿書 拿|彌迦書 彌|那鴻書 鴻|哈巴谷書 哈|西番雅書 番|哈該書 該|撒迦利亞書 亞|瑪拉基書 瑪|馬太福音 太|\
        馬可福音 可|路加福音 路|約翰福音 約 約翰|使徒行傳 徒|羅馬書 羅|哥林多前書 林前|哥林多後書 林後|加拉太書 加|以弗所書 弗|\
        腓立比書 腓|歌羅西書 西|帖撒羅尼迦前書 帖前|帖撒羅尼迦後書 帖後|提摩太前書 提前|提摩太後書 提後|提多書 多|腓利門書 門|\
        希伯來書 來|雅各書 雅|彼得前書 彼前|彼得後書 彼後|約翰一書 約一 約翰壹書 約壹|約翰二書 約二 約翰貳書 約貳|\
        約翰三書 約三 約翰參書 約參|猶大書 猶|啟示錄 啟 啓示錄 啓
        """.split(separator: "|").map { $0.split(separator: " ").map(String.init) }

    static func chineseShortName(_ book: Int) -> String { chineseBooks[book][1] }

    /// A whole name, a short form, or a start only one book has.
    static func chineseBookIndex(_ name: String) -> Int? {
        if let i = chineseBooks.firstIndex(where: { $0.contains(name) }) { return i }
        let starts = chineseBooks.indices.filter { chineseBooks[$0][0].hasPrefix(name) }
        return starts.count == 1 ? starts[0] : nil
    }
}
