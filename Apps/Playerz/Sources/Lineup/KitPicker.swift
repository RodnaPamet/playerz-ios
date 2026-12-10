import SwiftUI

/// A kit colour, as a swatch that opens the system colour picker.
struct KitPicker: View {
    let hex: String
    let label: String
    let chosen: (String) -> Void

    @State private var colour: Color

    init(hex: String, label: String, chosen: @escaping (String) -> Void) {
        self.hex = hex
        self.label = label
        self.chosen = chosen
        _colour = State(initialValue: LineupKit(hex).colour)
    }

    var body: some View {
        ColorPicker(label, selection: $colour, supportsOpacity: false)
            .labelsHidden()
            .accessibilityLabel(label)
            .onChange(of: colour) { _, now in
                let picked = LineupKit.hex(now)
                if picked != hex.uppercased() { chosen(picked) }
            }
    }
}
