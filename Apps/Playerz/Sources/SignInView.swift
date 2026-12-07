import AuthenticationServices
import SwiftUI

/// Sign-in, in the restyle's look (owner 2026-11-12: the app's dark band and
/// the «playerz» wordmark, the fields on a card below, not a full-colour
/// splash).
///
/// «Вход с Apple» above «Вход с Google» (projectZ#442, owner 2026-12-07; App
/// Review 4.8): Apple's own button, as agrent-ios has it. When Apple hides the
/// address, the person types a real one and confirms it with an emailed code
/// (`AppleEmailStepView`). Google whenever the build has the app's client.
/// A Release build has its server built in, so the server field is a
/// development build's only; so is the password form once Google is offered,
/// because the server answers the password grant only in test runs (#361).
struct SignInView: View {
    @Bindable var session: SessionModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var email = ""
    @State private var password = ""
    /// Apple's button takes any height it is given: a fixed one that grows with the text.
    @ScaledMetric(relativeTo: .body) private var appleButtonHeight: CGFloat = 50

    private var isDevelopmentBuild: Bool { SessionModel.bundledServer == nil }

    var body: some View {
        NavigationStack {
            Form {
                if isDevelopmentBuild {
                    Section(String(localized: "signIn.server")) {
                        TextField("https://…", text: $session.serverURL)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                    }
                    .brandListRow()
                }

                if let step = session.appleEmailStep {
                    AppleEmailStepView(session: session, step: step)
                } else {
                    providerButtons
                }

                if showsPasswordForm && session.appleEmailStep == nil {
                    passwordForm
                }
            }
            .brandPage()
            // Hidden with the system bar; still what VoiceOver calls the screen.
            .navigationTitle(String(localized: "signIn.title"))
            .brandHeader(.wordmark)
        }
    }

    @ViewBuilder
    private var providerButtons: some View {
        Section {
            // Apple's own button and its own words («Вход с Apple» in the
            // phone's language), first: equal at least to the other ways in.
            SignInWithAppleButton(.signIn) { request in
                session.prepareAppleRequest(request)
            } onCompletion: { result in
                Task { await session.completeAppleSignIn(result) }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: appleButtonHeight)
            .clipShape(.capsule)
            .disabled(session.busy)
        }
        .bareListRow()

        // A refusal shows under Google's button, or under the password form.
        if session.offersGoogle {
            Section {
                Button {
                    Task { await session.signInWithGoogle(using: webAuthenticationSession) }
                } label: {
                    if session.busy {
                        ProgressView().tint(Theme.Palette.onAccent)
                    } else {
                        Text(String(localized: "signIn.google"))
                    }
                }
                .buttonStyle(.brandPrimary)
                .disabled(session.busy)
            } footer: {
                if !showsPasswordForm, let error = session.signInError {
                    Text(error).foregroundStyle(Theme.Palette.danger)
                }
            }
            .bareListRow()
        }
    }

    private var showsPasswordForm: Bool { isDevelopmentBuild || !session.offersGoogle }

    @ViewBuilder
    private var passwordForm: some View {
        Section {
            TextField(String(localized: "signIn.email"), text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .autocorrectionDisabled()

            SecureField(String(localized: "signIn.password"), text: $password)
                .textContentType(.password)
        } footer: {
            if let error = session.signInError {
                Text(error).foregroundStyle(Theme.Palette.danger)
            }
        }
        .brandListRow()

        Section {
            Button {
                Task { await session.signIn(email: email, password: password) }
            } label: {
                if session.busy {
                    ProgressView().tint(Theme.Palette.onAccent)
                } else {
                    Text(String(localized: "signIn.submit"))
                }
            }
            .buttonStyle(.brandPrimary)
            .disabled(session.busy || email.isEmpty || password.isEmpty)
        }
        .bareListRow()
    }
}
