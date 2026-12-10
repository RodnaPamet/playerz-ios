import SwiftUI

/// «Нов отбор» (projectZ#751): a name and a size; the person stands in goal
/// and arranges the rest on the team's page, which opens next.
struct TeamCreateSheet: View {
    let model: TeamsModel
    @Bindable var session: SessionModel
    /// The new team, to open.
    let created: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var format = 5

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        BrandDarkSheet(title: String(localized: "teams.new"), subtitle: String(localized: "teams.new.hint")) {
            TextField(String(localized: "teams.name"), text: $name)
                .textInputAutocapitalization(.words)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .padding(Theme.Spacing.m)
                .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
                .onChange(of: name) { _, typed in
                    if typed.count > 40 { name = String(typed.prefix(40)) }
                }
            HStack(spacing: Theme.Spacing.s) {
                ForEach([5, 8, 11], id: \.self) { n in
                    if format == n {
                        Button("\(n)×\(n)") {}
                            .buttonStyle(.brandPrimary)
                            .accessibilityAddTraits(.isSelected)
                    } else {
                        Button("\(n)×\(n)") { format = n }
                            .buttonStyle(.brandSecondary)
                    }
                }
            }
            if let problem = model.problem {
                Text(problem)
                    .font(.subheadline)
                    .foregroundStyle(Theme.Palette.danger)
            }
            Button(String(localized: "teams.create"), action: create)
                .buttonStyle(.brandPrimary)
                .disabled(trimmed.isEmpty || model.busy)
                .padding(.top, Theme.Spacing.s)
        }
    }

    private func create() {
        Task {
            guard let id = await model.create(name: trimmed, format: format, session) else { return }
            dismiss()
            created(id)
        }
    }
}
