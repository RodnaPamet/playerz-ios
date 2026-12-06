import SwiftUI

/// A part of «Кръг»: its icon and title, then its rows.
struct CircleSection<Content: View>: View {
    let title: String
    let systemImage: String
    var subtitle: String?
    let content: Content

    init(_ title: String, systemImage: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            StatsSectionTitle(title, systemImage: systemImage, subtitle: subtitle)
            VStack(spacing: Theme.Spacing.s) { content }
        }
    }
}
