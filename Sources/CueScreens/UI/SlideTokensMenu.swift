import SwiftUI

/// Menu entries that put words in a text that fill themselves in from where the slide is (SlideFacts.swift).
struct SlideTokenButtons: View {
    @Binding var text: String

    var body: some View {
        Button("Presentation name, {title}") { text += "{title}" }
        Button("Slide number, {slide}") { text += "{slide}" }
        Button("Number of slides, {slides}") { text += "{slides}" }
        Button("Playlist name, {playlist}") { text += "{playlist}" }
        Button("Playlist header, {header}") { text += "{header}" }
        Menu("Next slide's text") {
            Button("Main text, {next}") { text += "{next}" }
            ForEach(Store.shared.boxNames, id: \.self) { n in Button("\(n), {next:\(n)}") { text += "{next:\(n)}" } }
        }
    }
}

/// In the theme editor: what a text box shows on slides that have nothing for it.
struct AutoTextRow: View {
    @Binding var box: ThemeBox

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("On slides without this text, show").font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
            HStack(spacing: 6) {
                TextField("Nothing", text: $box.autoText).textFieldStyle(.roundedBorder)
                Menu("Insert") {
                    SlideTokenButtons(text: $box.autoText)
                    Divider()
                    Button("Time, {time}") { box.autoText += "{time}" }
                    Button("Video countdown, {video}") { box.autoText += "{video}" }
                }.fixedSize().font(Signal.sans(11))
            }
        }
        .help("Fills this box on every slide that has other words, such as the song's name at the top. Words in braces keep themselves current.")
    }
}
