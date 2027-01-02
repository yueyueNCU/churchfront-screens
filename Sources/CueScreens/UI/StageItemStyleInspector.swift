import SwiftUI

/// How a stage item's words look: the theme editor's own controls, and the box behind the words.
struct StageItemStyleInspector: View {
    @Binding var item: StageItem

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ThemeTextInspector(style: $item.textStyle, sizes: 10...400)
            TextEffectsInspector(style: $item.textStyle, sentences: item.hasSentences)
            if [.currentText, .nextText].contains(item.kind), item.showChords {
                Text("Lines with chords above them don't take the gradient, the list or scrolling.")
                    .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
            }
            background
        }
    }

    private var background: some View {
        VStack(alignment: .leading, spacing: 8) {
            Caps(tr("Background"))
            HStack {
                ColorPicker("Color", selection: Binding(get: { (item.fill ?? .clear).color }, set: { item.fill = RGBA($0) }))
                Spacer()
                PillButton(title: tr("Transparent")) { item.fill = nil }
            }
            if item.fill != nil {
                row(tr("Corners"), $item.cornerRadius, usual: 0, 0...80)
            }
            row(tr("Padding"), $item.padding, usual: 8, 0...80)
        }
    }

    private func row(_ label: String, _ v: Binding<Double?>, usual: Double, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).foregroundStyle(Signal.inkMuted).frame(width: 92, alignment: .leading)
            Slider(value: Binding(get: { v.wrappedValue ?? usual }, set: { v.wrappedValue = $0.rounded() }), in: range)
            Text("\(Int(v.wrappedValue ?? usual))").font(Signal.mono(11)).frame(width: 28, alignment: .trailing)
        }
    }
}
