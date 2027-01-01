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

/// The Insert menu beside every text that can have words that fill themselves in. One menu, so each place offers all of them.
struct TextLinksMenu: View {
    @Binding var text: String
    var store = Store.shared

    var body: some View {
        Menu("Insert") {
            Section("From the slide on screen") { SlideTokenButtons(text: $text) }
            Section("Clock") {
                Button("Time, {time}") { text += "{time}" }
                Button("Time with seconds, {time:seconds}") { text += "{time:seconds}" }
                Button("Date, {date}") { text += "{date}" }
                Button("Day, {day}") { text += "{day}" }
                Button("Video countdown, {video}") { text += "{video}" }
            }
            if !store.show.timers.isEmpty {
                Section("Timers") {
                    ForEach(store.show.timers) { t in Button("\(t.name), {timer:\(t.name)}") { text += "{timer:\(t.name)}" } }
                }
            }
        }
        .fixedSize().font(Signal.sans(11))
        .help("Live words that keep themselves current on every screen")
    }
}

/// A stage item's own words.
struct StageTextRow: View {
    @Binding var text: String?

    var body: some View {
        let words = Binding(get: { text ?? "" }, set: { text = $0 })
        HStack {
            Caps(tr("Words"))
            Spacer()
            TextLinksMenu(text: words)
        }
        TextField("", text: words, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...5)
    }
}

/// For a message with fields named like a link to the slide: whether the operator types them or the slide fills them in.
struct MessageLinksRow: View {
    @Binding var message: MessageDef

    var body: some View {
        ForEach(MessageDef.slideLinks(in: message.template).filter { message.typedFields.contains($0) }, id: \.self) { name in
            HStack {
                Text("{\(name)} is typed by whoever shows the message.").foregroundStyle(.secondary)
                Button("Fill it in from the slide") { message.typedFields.removeAll { $0 == name } }
            }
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
                TextLinksMenu(text: $box.autoText)
            }
        }
        .help("Fills this box on every slide that has other words, such as the song's name at the top. Words in braces keep themselves current.")
    }
}
