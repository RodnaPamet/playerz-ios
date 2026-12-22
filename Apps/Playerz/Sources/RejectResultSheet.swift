import SwiftUI

/// «Оспори»: why, for the club, if they want to say. A dark sheet, as the
/// other notes' sheets («Да поискаме ли място?»).
struct RejectResultSheet: View {
    let send: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var note: String

    private static let maxLength = 500

    /// Half the screen, or all of it at the accessibility sizes, where half
    /// holds only the title and the field.
    static func detents(for size: DynamicTypeSize) -> Set<PresentationDetent> {
        size.isAccessibilitySize ? [.large] : [.medium, .large]
    }

    /// `note` is what is typed already: only a DEBUG harness gives one.
    init(note: String = "", send: @escaping (String) -> Void) {
        _note = State(initialValue: note)
        self.send = send
    }

    var body: some View {
        // The question above the field, not as its placeholder: at the
        // largest text sizes a placeholder is cut to the field's three lines.
        BrandDarkSheet(
            title: String(localized: "myBookings.result.reject"),
            subtitle: String(localized: "myBookings.result.rejectNote")
        ) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                // A label of its own: the question is the subtitle already,
                // and VoiceOver read it twice.
                TextField(
                    String(localized: "myBookings.result.rejectNoteLabel"),
                    text: $note,
                    prompt: Text(String(localized: "myBookings.result.rejectNoteHint")),
                    axis: .vertical
                )
                    // Grows to six lines, then scrolls inside: a long note
                    // left the count and «Изпрати» below the sheet's half.
                    .lineLimit(3...6)
                    .foregroundStyle(Theme.Palette.onHeader)
                    .padding(Theme.Spacing.m)
                    .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
                // Over the limit: a warning sign as well as brighter text,
                // so the greyed button says why.
                HStack(spacing: Theme.Spacing.xs) {
                    if note.count > Self.maxLength {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    }
                    Text(GameText.noteHint(left: Self.maxLength - note.count))
                }
                .font(.footnote)
                .foregroundStyle(.white.opacity(note.count > Self.maxLength ? 1 : 0.72))
            }
            Button(String(localized: "myBookings.result.rejectSend"), role: .destructive, action: submit)
                .buttonStyle(.brandPrimary)
                .disabled(note.count > Self.maxLength)
                .padding(.top, Theme.Spacing.s)
            Button(String(localized: "myBookings.result.back"), action: close)
                .buttonStyle(.brandSecondary)
        }
    }

    private func submit() {
        send(note)
    }

    private func close() {
        dismiss()
    }
}
