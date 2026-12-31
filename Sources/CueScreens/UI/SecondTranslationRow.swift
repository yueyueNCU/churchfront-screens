import SwiftUI

/// In the Bible window: a second translation for the same slides, the text box each one goes in, and the theme that
/// shows both.
struct SecondTranslationRow: View {
    let first: Bible
    @Binding var second: Bible?
    /// Bumped when the theme is picked: that is kept with the Mac's preferences, which the view doesn't watch.
    @State private var picks = 0
    var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Picker("Second translation", selection: Binding(get: { second?.abbreviation }, set: {
                    BibleLibrary.pickSecond($0); second = $0.flatMap(BibleLibrary.named)
                })) {
                    Text("None").tag(String?.none)
                    ForEach(BibleLibrary.all.filter { $0.abbreviation != first.abbreviation }, id: \.abbreviation) { Text(verbatim: $0.abbreviation).tag(Optional($0.abbreviation)) }
                }
                .fixedSize()
                .help("Shows both translations on the same slides, verse by verse")
                if let second { themePicker(BibleTools.boxes(first, second)) }
            }
            if let second {
                let b = BibleTools.boxes(first, second)
                HStack(spacing: 14) {
                    boxPicker(first, b.first)
                    boxPicker(second, b.second)
                }
            }
        }
        .font(Signal.bodySm)
    }

    private func boxPicker(_ bible: Bible, _ box: String) -> some View {
        let names = store.textBoxNames(own: store.defaultTheme)
        let known = names.order.filter { names.isLanguage($0) == true }
        let chosen = known.first { TextBoxNames.key($0) == TextBoxNames.key(box) } ?? box
        return Picker("Text box for \(bible.abbreviation)", selection: Binding(get: { chosen }, set: { new in store.editShow { $0.bibleBoxes[bible.abbreviation] = new } })) {
            ForEach(known.contains(chosen) ? known : known + [chosen], id: \.self) { Text(verbatim: $0).tag($0) }
        }
        .fixedSize()
        .help("The theme's text box this translation goes in. It is remembered.")
    }

    @ViewBuilder private func themePicker(_ b: BibleTools.Boxes) -> some View {
        let _ = picks
        if let t = BibleTools.theme(for: b) {
            Picker("Theme", selection: Binding(get: { t.id }, set: { BibleTools.pickTheme($0); picks += 1 })) {
                ForEach(BibleTools.themes(for: b)) { Text($0.name).tag($0.id) }
            }
            .fixedSize()
        } else {
            Text("No theme has a place for both yet.").foregroundStyle(Signal.warning)
            Button("Make one") { BibleTools.makeTheme(for: b); picks += 1 }
                .help("Adds a theme like the Scripture one, with the two translations side by side")
        }
    }
}
