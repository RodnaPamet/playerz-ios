import PhotosUI
import PlayerzAPI
import SwiftUI

/// The player's own picture (projectZ#668): chosen from Photos, made a square
/// JPEG on the phone (the server refuses HEIC, which is what the camera
/// writes), sent, and shown at once; or removed, after asking.
@MainActor @Observable
final class ProfilePictureModel {
    /// The picture just chosen, shown from the moment it is picked: while it
    /// goes up, and after, for as long as the server names it as the
    /// picture (`url`). No download and no initials in between.
    struct Sent {
        var image: UIImage
        /// The picture's address, once the server has it.
        var url: String?
        var saved = false
    }

    private(set) var sent: Sent?
    private(set) var busy = false
    /// What came of the last change, in the user's words. Set through
    /// `tell`, which reads it out too.
    private(set) var line: (text: String, failed: Bool)?

    /// Shows `text` under the card and reads it out. Posted from here, not
    /// from the line's view: that view comes and goes with `line`, and a
    /// view just inserted hears no change for its first value.
    private func tell(_ text: String, failed: Bool) {
        line = (text, failed)
        AccessibilityNotification.Announcement(text).post()
    }

    /// The picture to show over `avatarUrl`: the one just chosen, while it
    /// goes up and once it is what the server says. Nil: `avatarUrl` itself.
    func shown(over avatarUrl: String?) -> UIImage? {
        guard let sent else { return nil }
        return !sent.saved || sent.url == avatarUrl ? sent.image : nil
    }

    /// Reads the chosen photo, redraws it as a square JPEG and sends it.
    /// `saved` gets the picture's new address.
    func choose(_ item: PhotosPickerItem, _ session: SessionModel, saved: (String?) -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        tell(String(localized: "profile.picture.uploading"), failed: false)
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            tell(Self.text(.unreadable), failed: true)
            return
        }
        // Off the main actor: a 48 MP HEIC takes a moment to decode.
        let jpeg = await Task.detached(priority: .userInitiated) { MyAvatar.squareJPEG(data) }.value
        guard let jpeg, let image = UIImage(data: jpeg) else {
            tell(Self.text(.unreadable), failed: true)
            return
        }
        sent = Sent(image: image)
        guard let client = await session.client() else {
            sent = nil
            tell(Self.text(.failed), failed: true)
            return
        }
        switch await MyAvatar.upload(jpeg, with: client) {
        case let .saved(url):
            sent = Sent(image: image, url: url, saved: true)
            saved(url)
            tell(String(localized: "profile.picture.saved"), failed: false)
        case let .refused(refusal):
            // The picture before it comes back.
            sent = nil
            tell(Self.text(refusal), failed: true)
        }
    }

    /// Takes the picture away: the initials show. `saved` gets nil.
    func remove(_ session: SessionModel, saved: (String?) -> Void) async {
        // Busy before the first await, as in `choose`: two quick taps send
        // one DELETE, not two.
        guard !busy else { return }
        busy = true
        defer { busy = false }
        line = nil
        guard let client = await session.client() else {
            tell(Self.removalText(.failed), failed: true)
            return
        }
        switch await MyAvatar.remove(with: client) {
        case let .saved(url):
            sent = nil
            saved(url)
            tell(String(localized: "profile.picture.removed"), failed: false)
        case let .refused(refusal):
            tell(Self.removalText(refusal), failed: true)
        }
    }

    static func text(_ refusal: MyAvatar.Refusal) -> String {
        localized(key: "profile.picture.error.\(refusal.rawValue)")
    }

    /// A removal's refusal: «не се запази» would be wrong for it.
    static func removalText(_ refusal: MyAvatar.Refusal) -> String {
        refusal == .failed ? String(localized: "profile.picture.removeFailed") : text(refusal)
    }

    #if DEBUG
    /// A state for a screenshot (DebugHarness): the picture going up, or a refusal.
    func show(_ image: UIImage?, busy: Bool, line: (String, Bool)?) {
        sent = image.map { Sent(image: $0) }
        self.busy = busy
        self.line = line.map { (text: $0.0, failed: $0.1) }
    }
    #endif
}

/// The picture on the identity card in «Настройки», as a button: with none,
/// a tap opens Photos; with one, a choice of another or taking it away.
/// A camera badge says it can be changed; a spinner covers it while it goes up.
struct ProfilePictureButton: View {
    let name: String
    /// `Me.avatarUrl` as the server said it, and where it is fetched from.
    let avatarUrl: String?
    let url: URL?
    let model: ProfilePictureModel
    let session: SessionModel
    let saved: (String?) -> Void

    @State private var picking = false
    @State private var item: PhotosPickerItem?
    @State private var choosing = DebugLaunch.picture == "menu"
    @State private var confirmingRemoval = DebugLaunch.picture == "remove"

    var body: some View {
        let local = model.shown(over: avatarUrl)
        let hasPicture = local != nil || url != nil
        Button {
            if hasPicture { choosing = true } else { picking = true }
        } label: {
            BrandAvatar(name: name, url: url, image: local.map(Image.init(uiImage:)), side: 64)
                .overlay {
                    if model.busy {
                        ZStack {
                            Circle().fill(.black.opacity(0.45))
                            ProgressView().tint(.white)
                        }
                    }
                }
                .overlay(alignment: .bottomTrailing) { badge }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
        .accessibilityLabel(String(localized: "profile.picture.label"))
        .accessibilityValue(
            model.busy
                ? String(localized: "profile.picture.uploading")
                : hasPicture ? "" : String(localized: "profile.picture.none")
        )
        .accessibilityHint(
            hasPicture ? String(localized: "profile.picture.hintChange") : String(localized: "profile.picture.hintChoose")
        )
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            item = nil
            Task { await model.choose(picked, session, saved: saved) }
        }
        .confirmationDialog(
            String(localized: "profile.picture.label"),
            isPresented: $choosing,
            titleVisibility: .visible
        ) {
            Button(String(localized: "profile.picture.choose")) { picking = true }
            Button(String(localized: "profile.picture.remove"), role: .destructive) { confirmingRemoval = true }
            Button(String(localized: "common.cancel"), role: .cancel) {}
        }
        .alert(String(localized: "profile.picture.removeTitle"), isPresented: $confirmingRemoval) {
            Button(String(localized: "profile.picture.removeYes"), role: .destructive) {
                Task { await model.remove(session, saved: saved) }
            }
            Button(String(localized: "common.cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "profile.picture.removeBody"))
        }
    }

    private var badge: some View {
        Image(systemName: "camera.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.Palette.onAccent)
            .frame(width: 24, height: 24)
            .background(Theme.Palette.accentFill, in: .circle)
            .overlay(Circle().strokeBorder(Theme.Palette.card, lineWidth: 2))
            .offset(x: 2, y: 2)
            .accessibilityHidden(true)
    }
}

/// What came of the last change to the picture, under the card. The model
/// reads it out when it sets it.
struct ProfilePictureLine: View {
    let model: ProfilePictureModel

    var body: some View {
        if let line = model.line {
            Label(line.text, systemImage: line.failed ? "exclamationmark.triangle" : model.busy ? "arrow.up.circle" : "checkmark.circle")
                .font(.footnote)
                .foregroundStyle(line.failed ? Theme.Palette.danger : model.busy ? .secondary : Theme.Palette.success)
                .padding(.horizontal, Theme.Spacing.l)
        }
    }
}
