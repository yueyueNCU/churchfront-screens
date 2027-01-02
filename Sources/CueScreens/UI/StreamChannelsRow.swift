import SwiftUI

/// Which two channels of the sound input are left and right in the stream and in recordings.
/// Shows only for an input with more than two, such as a console on USB.
struct StreamChannelsRow: View {
    var b = Broadcast.shared

    var body: some View {
        if let device = b.soundDevice, let pick = b.soundPick(for: device) {
            let count = StereoPick.channels(of: device)
            let busy = b.recording || b.streaming
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    picker(tr("Left"), pick.left, count) { b.soundChannels[device.uniqueID] = [$0, pick.right] }
                    picker(tr("Right"), pick.right, count) { b.soundChannels[device.uniqueID] = [pick.left, $0] }
                }
                .disabled(busy)
                Text(busy ? tr("Stop first to change it") : tr("This input has \(count) channels. Pick the two that carry the stream mix."))
                    .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func picker(_ side: String, _ now: Int, _ count: Int, _ set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(side).font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
            Picker(side, selection: Binding(get: { now }, set: set)) {
                ForEach(1...count, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }.labelsHidden().fixedSize()
        }
    }
}
