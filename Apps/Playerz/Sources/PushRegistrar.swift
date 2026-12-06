import Foundation
import Observation
import PlayerzAPI
import UIKit
import UserNotifications

/// Registers this device for push, and tells the server about it.
///
/// ═══ WHEN IT ASKS: AT THE FIRST SIGNED-IN LAUNCH (owner, 2026-12-04) ═══
///
/// Notifications are on by default: the first time the app runs signed in,
/// iOS's own prompt appears, and an allowed phone is registered at once, so a
/// new message or a confirmed booking reaches it. It used to ask only after a
/// first booking, behind our own dialog, which left most phones unregistered.
/// iOS shows the prompt once; after that the answer lives in Settings, and the
/// booking-time offer (VenueDetailView) only appears while nobody has answered.
///
/// ═══ THE ENVIRONMENT IS DERIVED FROM THE BUILD ═══
///
/// A debug build registers with APNs SANDBOX; TestFlight and the App Store use
/// PRODUCTION. Getting it wrong is not a soft failure: the server sends to the
/// wrong host, Apple answers BadDeviceToken, and — before #208 — the row was
/// DELETED as a dead device. `POST /devices` now refuses a missing value rather
/// than defaulting, which is why this is explicit and not optional.
@MainActor
@Observable
final class PushRegistrar {
    static let shared = PushRegistrar()

    private(set) var deviceToken: String?
    private var registered = false

    /// SANDBOX for debug builds, PRODUCTION for everything shipped.
    static var environment: Components.Schemas.DeviceRegistration.environmentPayload {
        #if DEBUG
            .SANDBOX
        #else
            .PRODUCTION
        #endif
    }

    /// Has the user already been asked? Used to avoid offering twice.
    func alreadyDecided() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus != .notDetermined
    }

    /// Ask, then register. Only call this after our own dialog said yes.
    func requestAndRegister(_ session: SessionModel) async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else { return }
        } catch {
            return
        }

        // The token arrives through the app delegate, not from this call.
        UIApplication.shared.registerForRemoteNotifications()
        self.session = session
    }

    private weak var session: SessionModel?

    /// At launch and at sign-in: asks iOS the first time (on by default, owner
    /// 2026-12-04), and whenever notifications are allowed asks Apple for the
    /// token again (the usual iOS practice; it is the same token unless Apple
    /// changed it), so the server has this phone for this account. Signing out
    /// after a relaunch can then remove this phone's registration (#12).
    func enable(_ session: SessionModel) async {
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined, DebugLaunch.noPushPrompt { return }
        if status == .notDetermined {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            status = granted ? .authorized : .denied
        }
        guard status == .authorized || status == .provisional else { return }
        self.session = session
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// After signing out: the next account to sign in here registers the token
    /// again, which also moves it off the old one if its removal failed.
    func signedOut() {
        registered = false
    }

    /// Called by the app delegate when Apple hands back a token.
    func tokenArrived(_ data: Data) {
        let hex = data.map { String(format: "%02x", $0) }.joined()
        deviceToken = hex
        guard !registered, let session else { return }
        registered = true
        Task { await register(hex, session: session) }
    }

    private func register(_ token: String, session: SessionModel) async {
        guard let client = await session.client() else { return }
        _ = try? await client.registerDevice(
            .init(
                body: .json(
                    .init(
                        deviceToken: token,
                        bundleId: Bundle.main.bundleIdentifier ?? "bg.playerz.app",
                        environment: Self.environment,
                        deviceName: UIDevice.current.name,
                        osVersion: UIDevice.current.systemVersion
                    )
                )
            )
        )
        // A failure here is silent on purpose. Registration is an enhancement
        // to a booking that has already succeeded; an error about push beside a
        // confirmed court reads as though the booking itself went wrong.
    }
}
