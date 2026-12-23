import AuthenticationServices
import Foundation
import Observation
import SwiftUI
import PlayerzAPI

/// The app's view of the session.
///
/// A thin shell over `PlayerzSession`, which is where the decisions live. This
/// exists to give SwiftUI something observable and to turn thrown errors into
/// a message the screen can show.
@MainActor
@Observable
final class SessionModel {
    enum State { case unknown, signedOut, signedIn }

    /// The dev server, reachable from the device or simulator.
    ///
    /// Editable on the sign-in screen rather than baked in: a cloudflared quick
    /// tunnel gets a fresh hostname every run, so a hardcoded value only ever
    /// ships a dead URL.
    ///
    /// `PLAYERZ_SERVER_URL` pre-fills it, which is how a simulator or CI run
    /// avoids typing one in:
    ///
    ///     SIMCTL_CHILD_PLAYERZ_SERVER_URL=https://… xcrun simctl launch booted bg.playerz.app
    ///
    /// Reading an environment variable is inert in a shipped build — nothing
    /// sets it — so this needs no #if and cannot change release behaviour.
    ///
    /// A Release build (TestFlight) has the server built in instead
    /// (`bundledServer`) and shows no field for it.
    var serverURL: String = ProcessInfo.processInfo.environment["PLAYERZ_SERVER_URL"] ?? bundledServer ?? ""

    /// The server this build was made for: Info.plist `PlayerzServerURL`,
    /// from the build setting of the same name (project.yml: playerz.bg in
    /// Release, empty in Debug). Nil when there is none.
    nonisolated static let bundledServer: String? = infoValue("PlayerzServerURL")

    /// The app's iOS OAuth client (Info.plist `PlayerzGoogleClientID`), nil
    /// until the build has one: no client, no Google button.
    nonisolated static let googleClientID: String? = infoValue("PlayerzGoogleClientID")

    private nonisolated static func infoValue(_ key: String) -> String? {
        let value = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespaces)
        return value?.isEmpty == false ? value : nil
    }

    /// Whether «Вход с Google» is offered: this build has a client for it.
    var offersGoogle: Bool { Self.googleClientID.flatMap { GoogleOAuth(clientID: $0) } != nil }
    private(set) var state: State = .unknown
    private(set) var signInError: String?
    private(set) var busy = false
    /// Which modules this server has on (#16); everything until it says.
    private(set) var modules: Modules = .unknown
    /// An invite link opened in the app (#14), shown once signed in; kept
    /// across signing in, as the web returns to the invite after its sign-in.
    var pendingInvite: PendingInvite? = DebugLaunch.invite.map(PendingInvite.init(token:))
    /// The bell's count (#15), read every minute by RootView and set to what
    /// the server answers when the list marks everything read.
    var notificationsUnread = 0
    /// The bell's list, open over the tabs.
    var notificationsOpen = DebugLaunch.notifications
    /// A screen to open over the tabs: a tapped push (#15).
    var pendingLink: AppLink? = DebugLaunch.link.flatMap(AppLink.init(path:))
    /// A link that came while «Известия» was open (#56): the list is a
    /// full-screen cover on the view that presents `pendingLink`, and a sheet
    /// cannot rise from under it, so the list closes and this follows.
    var linkAfterNotifications: AppLink?
    /// The same for an invite link opened while the list was up.
    var inviteAfterNotifications: PendingInvite?
    /// The conversation on screen, if one is: a push for it needs no second
    /// copy over it (#56), its screen polls for the new message itself.
    var conversationOnScreen: String?
    /// The app's language (AppLanguageChoice): Bulgarian unless chosen.
    private(set) var language: AppLanguage.Code = AppLanguageChoice.current

    /// A language chosen in «Профил»: the texts change at once, and the
    /// account follows (its emails and pushes).
    func chooseLanguage(_ code: AppLanguage.Code) async {
        guard code != language else { return }
        AppLanguageChoice.apply(code)
        language = code
        _ = await session?.saveLanguage(code)
    }

    /// A tab a link asked for; RootView switches to it. `.messages` is the
    /// inbox, which PlayerShell lays over the tabs.
    var requestedTab: DebugLaunch.Tab?
    /// The inbox, a layer over the tabs (PlayerShell) from a header's messages
    /// button. A layer, not a cover: every sheet still presents over it.
    var messagesOpen = DebugLaunch.tab == .messages
    /// Unread conversations and requests, for that button's dot: read every
    /// minute by RootView, and by the inbox whenever it loads.
    var messagesUnread = 0
    /// A screen of «Начало» asked for from elsewhere («Създай»).
    var homeRequest: HomeScreen?

    enum HomeScreen: Equatable { case clubs, coaches, newGame, sport(String) }

    /// Профил's «Кръг» asked for from elsewhere: a close-circle notice.
    var circleRequested = false

    /// «Начало» on its club list, or on «Треньори».
    func showHome(_ screen: HomeScreen) {
        homeRequest = screen
        requestedTab = .play
    }

    /// Raised when an action was refused for want of a confirmed phone
    /// (`PHONE_REQUIRED`, #11): RootView opens the phone step over the screen.
    var phoneStepNeeded = false

    private var session: PlayerzSession?

    /// Whether `link` is a whole tab rather than one screen.
    func isTab(_ link: AppLink) -> Bool {
        switch link {
        case .bookings, .messages, .games, .sport, .circle, .invitations: true
        case .booking, .conversation: false
        }
    }

    /// Open `link`: a tab is switched to, a screen opened over the tabs. A
    /// module the server has off opens nothing (#16).
    func open(_ link: AppLink) {
        switch link {
        // An invitation to a game waits on top of «Предстоящи».
        case .bookings, .invitations: requestedTab = .bookings
        case .messages: if modules.messaging { requestedTab = .messages }
        case .games: if modules.openPlay { requestedTab = .games }
        // The fact of the week: «Начало» on that sport's clubs.
        case let .sport(sport): showHome(.sport(sport))
        case .circle:
            circleRequested = true
            requestedTab = .profile
        case let .conversation(id):
            guard modules.messaging, id != conversationOnScreen else { return }
            present(link)
        case .booking: present(link)
        }
    }

    private func present(_ link: AppLink) {
        if notificationsOpen {
            linkAfterNotifications = link
            notificationsOpen = false
        } else {
            pendingLink = link
        }
    }

    /// The bell's count: the first page's `unreadCount`. A failed read keeps
    /// the count it had.
    func refreshNotificationCount() async {
        guard let client = await client(),
              let page = try? await client.listMyNotifications(query: .init(limit: 1)).ok.body.json.data
        else { return }
        notificationsUnread = page.unreadCount
    }

    /// A link the app was opened with. Answers whether it was one of ours.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let token = BookingInviteLink.token(in: url) else { return false }
        // Presented from the view «Известия» covers, as a push's screen is (#56).
        if notificationsOpen {
            inviteAfterNotifications = PendingInvite(token: token)
            notificationsOpen = false
        } else {
            pendingInvite = PendingInvite(token: token)
        }
        return true
    }

    /// Restore a session from the Keychain, if the URL is already known.
    func restore() async {
        guard let url = URL(string: serverURL), !serverURL.isEmpty else {
            state = .signedOut
            return
        }
        let s = PlayerzSession(baseURL: url)
        session = s
        state = await s.isSignedIn ? .signedIn : .signedOut
        await refreshModules()
        // A DEBUG launch with credentials signs in as THEM (DebugLaunch): a
        // session kept from an earlier launch would otherwise win.
        if let debug = DebugLaunch.credentials {
            if state == .signedIn { await signOut() }
            await signIn(email: debug.email, password: debug.password)
        }
    }

    func signIn(email: String, password: String) async {
        guard let url = URL(string: serverURL), url.scheme != nil else {
            signInError = String(localized: "signIn.failed")
            return
        }

        busy = true
        signInError = nil
        defer { busy = false }

        let s = PlayerzSession(baseURL: url)
        do {
            try await s.signIn(email: email, password: password)
            await adopt(s)
        } catch SessionError.invalidCredentials {
            // One message for both "no such account" and "wrong password".
            // `authorize()` equalises bcrypt timing precisely so the response
            // cannot enumerate accounts; distinguishing them here would undo it.
            signInError = String(localized: "signIn.invalid")
        } catch SessionError.throttled {
            signInError = String(localized: "signIn.throttled")
        } catch {
            signInError = String(localized: "signIn.failed")
        }
    }

    /// Sign in with Google (`GoogleOAuth`): Google's page in a sheet that
    /// keeps no cookies, the code traded for an ID token, the token for a
    /// session. Closing the sheet is not an error.
    func signInWithGoogle(using web: WebAuthenticationSession) async {
        guard let flow = Self.googleClientID.flatMap({ GoogleOAuth(clientID: $0) }),
              let url = URL(string: serverURL), url.scheme != nil
        else {
            signInError = String(localized: "signIn.failed")
            return
        }

        busy = true
        signInError = nil
        defer { busy = false }

        do {
            // Ephemeral, as Agrent's sign-in sheet is: the person picks the
            // account every time rather than inheriting Safari's.
            let callback = try await web.authenticate(
                using: flow.authorizationURL,
                callbackURLScheme: flow.callbackScheme,
                preferredBrowserSession: .ephemeral
            )
            let code = try flow.code(from: callback)
            // Its own session, so Google's answer is never cached; a session
            // that is not `.shared` lives until it is invalidated.
            let google = URLSession(configuration: .ephemeral)
            defer { google.finishTasksAndInvalidate() }
            let (data, response) = try await google.data(for: flow.tokenRequest(code: code))
            let idToken = try GoogleOAuth.idToken(
                from: data, status: (response as? HTTPURLResponse)?.statusCode ?? 0
            )
            let s = PlayerzSession(baseURL: url)
            try await s.signIn(
                googleIDToken: idToken,
                language: language
            )
            await adopt(s)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch GoogleOAuthError.declined {
            return
        } catch SessionError.throttled {
            signInError = String(localized: "signIn.throttled")
        } catch let SessionError.refused(code) {
            signInError = switch code {
            case "SIGN_IN_METHOD_DISABLED": String(localized: "signIn.googleOff")
            case "EMAIL_REQUIRED", "EMAIL_UNVERIFIED": String(localized: "signIn.googleNoEmail")
            default: String(localized: "signIn.failed")
            }
        } catch {
            signInError = String(localized: "signIn.failed")
        }
    }

    // MARK: - Sign in with Apple (projectZ#442, as agrent-ios#193)

    /// A hidden-address Apple sign-in, between Apple's sheet and the session:
    /// the address to type, then the code sent to it.
    enum AppleEmailStep: Equatable {
        case email(ticket: String)
        case code(challenge: String, email: String)
    }

    /// Apple requests waiting for their answer: each request's `state` → the
    /// raw nonce whose hash Apple was given. Bounded: a request Apple never
    /// answers leaves its entry behind.
    private var appleNonces: [String: String] = [:]
    /// The session a hidden-address sign-in finishes on.
    private var appleSession: PlayerzSession?
    private(set) var appleEmailStep: AppleEmailStep?

    /// Apple's sheet is about to open: a fresh nonce, its hash to Apple, and
    /// the email scope (an account is found by its address, as Google's is).
    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        let raw = AppleNonce.make()
        let key = UUID().uuidString
        if appleNonces.count >= 8 { appleNonces.removeAll() }
        appleNonces[key] = raw
        request.state = key
        request.requestedScopes = [.fullName, .email]
        request.nonce = AppleNonce.hashed(raw)
    }

    /// Apple's answer: trade its identity token for this app's session, or
    /// go on to the address step when Apple hid the address.
    func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        guard !busy else { return }
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                signInError = String(localized: "signIn.appleUnavailable")
            }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let key = credential.state,
                  // Used up here, whatever happens next: a retry is a new
                  // request with a new nonce.
                  let raw = appleNonces.removeValue(forKey: key),
                  let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8),
                  let url = URL(string: serverURL), url.scheme != nil
            else {
                signInError = String(localized: "signIn.failed")
                return
            }
            busy = true
            signInError = nil
            defer { busy = false }
            let s = PlayerzSession(baseURL: url)
            do {
                try await s.signIn(
                    apple: AppleCredential(
                        identityToken: token,
                        nonce: raw,
                        givenName: credential.fullName?.givenName,
                        familyName: credential.fullName?.familyName
                    ),
                    language: language
                )
                await adopt(s)
            } catch let SessionError.realEmailRequired(ticket) {
                appleSession = s
                appleEmailStep = .email(ticket: ticket)
            } catch {
                signInError = Self.appleError(error)
            }
        }
    }

    /// The address the person reads: a code goes there.
    func submitAppleEmail(_ email: String) async {
        guard case let .email(ticket) = appleEmailStep, let s = appleSession else { return }
        let typed = email.trimmingCharacters(in: .whitespaces)
        busy = true
        signInError = nil
        defer { busy = false }
        do {
            let challenge = try await s.appleEmail(ticket: ticket, email: typed)
            appleEmailStep = .code(challenge: challenge, email: typed)
        } catch {
            signInError = Self.appleError(error)
            if case SessionError.refused("APPLE_SIGN_IN_EXPIRED") = error { cancelAppleEmail(keepError: true) }
        }
    }

    /// The code from that email: signed in.
    func submitAppleCode(_ code: String) async {
        guard case let .code(challenge, _) = appleEmailStep, let s = appleSession else { return }
        busy = true
        signInError = nil
        defer { busy = false }
        do {
            try await s.appleConfirm(challenge: challenge, code: code)
            appleEmailStep = nil
            appleSession = nil
            await adopt(s)
        } catch {
            signInError = Self.appleError(error)
        }
    }

    /// Back to the buttons: this Apple sign-in is dropped.
    func cancelAppleEmail(keepError: Bool = false) {
        appleEmailStep = nil
        appleSession = nil
        if !keepError { signInError = nil }
    }

    /// A refusal of the Apple sign-in or its address steps, in the person's words.
    private static func appleError(_ error: Error) -> String {
        switch error {
        case SessionError.throttled: String(localized: "signIn.throttled")
        case SessionError.refused("SIGN_IN_METHOD_DISABLED"): String(localized: "signIn.appleOff")
        case SessionError.refused("EMAIL_REQUIRED"), SessionError.refused("EMAIL_UNVERIFIED"):
            String(localized: "signIn.appleNoEmail")
        case SessionError.refused("EMAIL_INVALID"): String(localized: "signIn.apple.emailInvalid")
        case SessionError.refused("EMAIL_IS_RELAY"): String(localized: "signIn.apple.emailIsRelay")
        case SessionError.refused("EMAIL_CODE_WRONG"): String(localized: "signIn.apple.codeWrong")
        case SessionError.refused("EMAIL_CODE_EXPIRED"): String(localized: "signIn.apple.codeExpired")
        case SessionError.refused("APPLE_SIGN_IN_EXPIRED"): String(localized: "signIn.apple.expired")
        default: String(localized: "signIn.failed")
        }
    }

    /// A session from any sign-in becomes the app's.
    private func adopt(_ s: PlayerzSession) async {
        session = s
        state = .signedIn
        assistantRefused = false
        // This phone's token, if notifications are allowed, now belongs to
        // this account (#12).
        await PushRegistrar.shared.enable(self)
        await refreshModules()
    }

    /// Delete the account (playerz-ios#9). On success the server has already
    /// ended every session, so this device is simply signed out.
    func deleteAccount() async -> AccountDeletion {
        guard let session else { return .failed }
        let outcome = await session.deleteAccount()
        if outcome == .deleted {
            // The server removed this account's devices with it.
            PushRegistrar.shared.signedOut()
            self.session = nil
            state = .signedOut
        }
        return outcome
    }

    /// The account's data, as the server's file (`GET /me/export`).
    /// Whether the account may be deleted now (projectZ#628); nil if unknown.
    func deletionCheck() async -> DeletionCheck? {
        await session?.deletionCheck()
    }

    func exportData() async throws -> Data {
        guard let session else { throw DataExportError.notSignedIn }
        return try await session.exportData()
    }

    /// The texts still to accept (#10).
    func owedTexts() async throws -> OwedTexts {
        guard let session else { throw LegalStepError.notSignedIn }
        return try await session.owedTexts()
    }

    /// Accept every text in force.
    func acceptTexts() async throws -> OwedTexts {
        guard let session else { throw LegalStepError.notSignedIn }
        return try await session.acceptTexts()
    }

    /// A legal text on the web (`/terms`, `/privacy`), where it is read.
    func legalTextURL(_ id: String) -> URL? {
        guard var parts = URLComponents(string: serverURL), parts.host != nil else { return nil }
        parts.path = "/\(id)"
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    /// The web's contact form, where a club account asks to be deleted
    /// (`CONTACT_FORM_HREF` on the server: the home page's clubs section).
    var contactFormURL: URL? {
        guard var parts = URLComponents(string: serverURL), parts.host != nil else { return nil }
        parts.path = "/"
        parts.query = nil
        parts.fragment = "clubs"
        return parts.url
    }

    /// Ask the server which modules are on. A failed read keeps what was known.
    /// Whether it offers «Асистент» is asked with them: both are switches
    /// that can change while the app is open.
    func refreshModules() async {
        let config = await session?.config()
        if let fresh = config?.modules { modules = fresh }
        await refreshAssistant(flag: config?.assistant)
    }

    // MARK: - «Асистент» (#122, projectZ#704)

    /// The server offers the assistant to this account: `GET /config`'s
    /// `assistant` flag, read with the token (#151). A server deployed before
    /// the flag is asked of the memory list instead, which answers 404
    /// `ASSISTANT_DISABLED` while it is off. Off until the server says.
    private(set) var assistantOffered = false
    /// Refused for this account (403 `ASSISTANT_PLAYERS_ONLY`): hidden until
    /// the next sign-in.
    private(set) var assistantRefused = false

    /// The launcher and «Какво помни асистентът» are shown.
    var showsAssistant: Bool { assistantOffered && !assistantRefused }

    /// Re-asked on launch and on every return to the foreground, with the
    /// modules. `flag` is what `/config` said, nil when it did not. A failed
    /// read keeps what was known.
    private func refreshAssistant(flag: Bool?) async {
        guard let client = await client() else {
            assistantOffered = false
            return
        }
        if let offered = await AssistantAPI.isOffered(flag: flag, client: client) { assistantOffered = offered }
    }

    /// A question refused because the assistant is not here: the button goes.
    func noticeAssistant(_ refused: AssistantAskError?) {
        switch refused {
        case .disabled: assistantOffered = false
        case .playersOnly: assistantRefused = true
        default: break
        }
    }

    /// A fresh conversation for a sheet: questions go through this session's
    /// client, and the connection is held while the app steps out.
    func assistantStore() -> AssistantStore {
        AssistantStore(ask: { [weak self] ask in
            guard let client = await self?.client() else { throw AssistantAskError.signedOut }
            return try await AssistantAPI.ask(ask, client: client)
        }, hold: AssistantKeepAlive())
    }

    /// The account's language follows the app's (#13): written when they
    /// differ, at launch and after signing in. Changing the app's language in
    /// iOS Settings relaunches it, so this sees every change.
    func followLanguage(of me: Components.Schemas.Me) async {
        let code = language
        guard me.locale != code.rawValue, let session else { return }
        _ = await session.saveLanguage(code)
    }

    /// A refusal from any screen: one that needs the phone step opens it.
    func notice(refusal code: String?) {
        if code == "PHONE_REQUIRED" { phoneStepNeeded = true }
    }

    /// The phone step (#11).
    func startPhone(_ number: String) async throws -> PhoneCode {
        guard let session else { throw PhoneStepError.notSignedIn }
        return try await session.startPhone(number)
    }

    func confirmPhone(_ number: String, code: String, challenge: String) async throws {
        guard let session else { throw PhoneStepError.notSignedIn }
        try await session.confirmPhone(number, code: code, challenge: challenge)
        phoneStepNeeded = false
    }

    /// «Не сега», remembered per account on this phone, as the web remembers
    /// it per browser: the step is offered once, then only when an action
    /// needs it.
    func wasAskedForPhone(_ userId: String) -> Bool {
        UserDefaults.standard.bool(forKey: "phone.asked.\(userId)")
    }

    func rememberAskedForPhone(_ userId: String) {
        UserDefaults.standard.set(true, forKey: "phone.asked.\(userId)")
    }

    /// A step of the booking funnel, for the club's counts (#17). Never waited
    /// on by a screen: a count must not slow a booking.
    func send(_ event: UsageBeacon, venueId: String) {
        guard let session else { return }
        Task { await session.send(event, venueId: venueId) }
    }

    func signOut() async {
        // This phone's registration goes with the session (#12).
        try? await session?.signOut(unregistering: PushRegistrar.shared.deviceToken)
        PushRegistrar.shared.signedOut()
        session = nil
        state = .signedOut
        assistantOffered = false
        assistantRefused = false
    }

    /// An authenticated client, or nil when signed out. A session the server
    /// ended (its refresh refused, which drops the tokens) shows the sign-in
    /// screen here, wherever the next call came from.
    func client() async -> Client? {
        guard let session else { return nil }
        if await endIfSessionGone() { return nil }
        return await session.client()
    }

    /// Signed out on this phone because the server ended the session (owner
    /// 2026-12-19). True when it did; nothing to tell the server, which ended it.
    @discardableResult
    func endIfSessionGone() async -> Bool {
        guard let session, await !session.isSignedIn else { return false }
        PushRegistrar.shared.signedOut()
        self.session = nil
        state = .signedOut
        assistantOffered = false
        assistantRefused = false
        return true
    }
}
