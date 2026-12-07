import SwiftUI

/// Sign in with Apple with a hidden address (projectZ#442, owner decision
/// 2026-10-14): an account is found by the address the person reads, so they
/// type it, and a code sent there confirms it. «Назад» drops this sign-in.
struct AppleEmailStepView: View {
    @Bindable var session: SessionModel
    let step: SessionModel.AppleEmailStep

    @State private var email = ""
    @State private var code = ""

    var body: some View {
        Section {
            switch step {
            case .email:
                Text(String(localized: "signIn.apple.emailIntro"))
                TextField(String(localized: "signIn.email"), text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .autocorrectionDisabled()
            case let .code(_, sentTo):
                Text(String(localized: "signIn.apple.codeIntro \(sentTo)"))
                TextField(String(localized: "signIn.apple.code"), text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
            }
        } footer: {
            if let error = session.signInError {
                Text(error).foregroundStyle(Theme.Palette.danger)
            }
        }
        .brandListRow()

        Section {
            Button(action: submit) {
                if session.busy {
                    ProgressView().tint(Theme.Palette.onAccent)
                } else {
                    Text(isEmailStep ? String(localized: "signIn.apple.sendCode") : String(localized: "signIn.apple.confirm"))
                }
            }
            .buttonStyle(.brandPrimary)
            .disabled(session.busy || (isEmailStep ? !email.contains("@") : digits.count != 6))
            Button(String(localized: "signIn.apple.back"), action: back)
                .buttonStyle(.brandSecondary)
                .disabled(session.busy)
        }
        .bareListRow()
    }

    private var isEmailStep: Bool {
        if case .email = step { return true }
        return false
    }

    /// The code as typed or pasted («123 456»): its digits, at most six.
    private var digits: String { String(code.filter(\.isNumber).prefix(6)) }

    private func submit() {
        Task {
            if isEmailStep {
                await session.submitAppleEmail(email)
            } else {
                await session.submitAppleCode(digits)
            }
        }
    }

    private func back() {
        session.cancelAppleEmail()
    }
}
