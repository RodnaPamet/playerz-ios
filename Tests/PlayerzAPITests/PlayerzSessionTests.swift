import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Answers canned JSON, and records what was asked.
private actor StubTransport: ClientTransport {
    struct Reply { let status: Int; let body: String }

    private var replies: [String: Reply]
    private(set) var calls: [String] = []

    init(_ replies: [String: Reply]) { self.replies = replies }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        calls.append(operationID)
        guard let reply = replies[operationID] else {
            return (HTTPResponse(status: .notFound), nil)
        }
        return (
            HTTPResponse(
                status: .init(code: reply.status),
                headerFields: [.contentType: "application/json"]
            ),
            HTTPBody(reply.body)
        )
    }

    func recorded() -> [String] { calls }
}

/// Succeeds for some operations and THROWS for others.
///
/// A 500 is not the interesting failure: the generated client turns it into an
/// `.undocumented` case rather than throwing, so a sign-out ordered
/// server-call-first still reaches the local clear. A dropped connection does
/// throw, and that is the case that decides whether the token survives on the
/// device.
private actor FlakyTransport: ClientTransport {
    struct Offline: Error {}

    private let ok: [String: String]
    private let offline: Set<String>

    init(ok: [String: String], offline: Set<String>) {
        self.ok = ok
        self.offline = offline
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        if offline.contains(operationID) { throw Offline() }
        guard let json = ok[operationID] else { return (HTTPResponse(status: .notFound), nil) }
        return (
            HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]),
            HTTPBody(json)
        )
    }
}

/// Answers like StubTransport, and keeps each request's Authorization header.
private actor RecordingTransport: ClientTransport {
    private let replies: [String: String]
    private(set) var authorization: [String: String?] = [:]

    init(_ replies: [String: String]) { self.replies = replies }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        authorization[operationID] = request.headerFields[.authorization]
        guard let json = replies[operationID] else {
            return (HTTPResponse(status: .noContent), nil)
        }
        return (
            HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]),
            HTTPBody(json)
        )
    }

    func header(_ operationID: String) -> String?? { authorization[operationID] }
}

private func tokensJSON(refresh: String?) -> String {
    let refreshField = refresh.map { "\"\($0)\"" } ?? "null"
    return """
    {"data":{"tokenType":"Bearer","accessToken":"access-1",
    "expiresAt":"2030-01-01T00:00:00Z","expiresIn":900,
    "refreshToken":\(refreshField),"refreshExpiresAt":"2030-02-01T00:00:00Z"}}
    """
}

private let BASE = URL(string: "https://api.playerz.test")!

@Suite("PlayerzSession")
struct PlayerzSessionTests {
    @Test("a successful sign-in stores the session")
    func signInStores() async throws {
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport(["authSignIn": .init(status: 200, body: tokensJSON(refresh: "r1"))])
        )

        try await session.signIn(email: "a@b.bg", password: "pw")

        #expect(await session.isSignedIn)
        #expect(persistence.peek?.accessToken == "access-1")
        #expect(persistence.peek?.refreshToken == "r1", "it must reach the Keychain, not just memory")
    }

    @Test("a sign-in with NO refresh token is refused")
    func signInWithoutRefreshTokenFails() async throws {
        // The server omits refreshToken only on a REFRESH inside its rotation
        // grace window. On a sign-in it would leave a session that dies with
        // its 15-minute access token and cannot be renewed — a "success" the
        // user experiences as being logged out a quarter of an hour later.
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport(["authSignIn": .init(status: 200, body: tokensJSON(refresh: nil))])
        )

        await #expect(throws: SessionError.noRefreshToken) {
            try await session.signIn(email: "a@b.bg", password: "pw")
        }
        #expect(await session.isSignedIn == false)
        #expect(persistence.peek == nil, "a half-session must not be stored")
    }

    @Test("401 is invalidCredentials, not a generic failure")
    func unauthorizedMapsCleanly() async throws {
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: MemoryPersistence(),
            transport: StubTransport([
                "authSignIn": .init(status: 401, body: #"{"error":{"code":"UNAUTHORIZED","message":"no"}}"#)
            ])
        )

        await #expect(throws: SessionError.invalidCredentials) {
            try await session.signIn(email: "a@b.bg", password: "wrong")
        }
    }

    @Test("a Google ID token is sent as the google grant and stores the session")
    func googleGrant() async throws {
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport(["authSignIn": .init(status: 200, body: tokensJSON(refresh: "r1"))])
        )

        try await session.signIn(googleIDToken: "h.p.s", language: .en)

        #expect(await session.isSignedIn)
        #expect(persistence.peek?.refreshToken == "r1")
    }

    @Test("a 403 keeps the server's code: Google off, or no verified address")
    func forbiddenKeepsTheCode() async throws {
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: MemoryPersistence(),
            transport: StubTransport([
                "authSignIn": .init(
                    status: 403, body: #"{"error":{"code":"SIGN_IN_METHOD_DISABLED","message":"no"}}"#
                )
            ])
        )

        await #expect(throws: SessionError.refused("SIGN_IN_METHOD_DISABLED")) {
            try await session.signIn(googleIDToken: "h.p.s", language: .bg)
        }
        #expect(await session.isSignedIn == false)
    }

    @Test("Sign in with Apple sends the apple grant and stores the session")
    func appleGrant() async throws {
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport(["authSignIn": .init(status: 200, body: tokensJSON(refresh: "r1"))])
        )

        try await session.signIn(
            apple: AppleCredential(identityToken: "h.p.s", nonce: "n", givenName: "Ана", familyName: ""),
            language: .bg
        )

        #expect(await session.isSignedIn)
        #expect(persistence.peek?.refreshToken == "r1")
    }

    @Test("Apple's hidden address: the ticket, then the address, then the code")
    func appleHiddenAddress() async throws {
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport([
                "authSignIn": .init(
                    status: 403,
                    body: #"{"error":{"code":"REAL_EMAIL_REQUIRED","message":"no","details":{"ticket":"t1"}}}"#
                ),
                "authAppleEmail": .init(status: 200, body: #"{"data":{"challenge":"c1","expiresInSeconds":600}}"#),
                "authAppleConfirm": .init(status: 200, body: tokensJSON(refresh: "r2")),
            ])
        )
        let credential = AppleCredential(identityToken: "h.p.s", nonce: "n", givenName: nil, familyName: nil)

        await #expect(throws: SessionError.realEmailRequired(ticket: "t1")) {
            try await session.signIn(apple: credential, language: .bg)
        }
        #expect(await session.isSignedIn == false)
        #expect(try await session.appleEmail(ticket: "t1", email: "ana@example.bg") == "c1")
        try await session.appleConfirm(challenge: "c1", code: "123456")
        #expect(await session.isSignedIn)
        #expect(persistence.peek?.refreshToken == "r2")
    }

    @Test("a wrong code keeps the server's code")
    func appleWrongCode() async throws {
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: MemoryPersistence(),
            transport: StubTransport([
                "authAppleConfirm": .init(status: 400, body: #"{"error":{"code":"EMAIL_CODE_WRONG","message":"no"}}"#)
            ])
        )
        await #expect(throws: SessionError.refused("EMAIL_CODE_WRONG")) {
            try await session.appleConfirm(challenge: "c1", code: "000000")
        }
    }

    @Test("Apple is given the nonce's SHA-256, as the server computes it")
    func appleNonce() {
        // SHA-256("abc"), the FIPS 180-2 test vector.
        #expect(AppleNonce.hashed("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let a = AppleNonce.make(), b = AppleNonce.make()
        #expect(a.count == 64 && a != b)
        #expect(a.allSatisfy { $0.isHexDigit && !$0.isUppercase })
    }

    @Test("429 is distinguishable from a wrong password")
    func throttledMapsCleanly() async throws {
        // These must differ: "wrong password" sends someone to reset a password
        // that works. The server throttles per IP on attempt eleven regardless
        // of whether the address exists.
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: MemoryPersistence(),
            transport: StubTransport([
                "authSignIn": .init(status: 429, body: #"{"error":{"code":"RATE_LIMITED","message":"no"}}"#)
            ])
        )

        await #expect(throws: SessionError.throttled) {
            try await session.signIn(email: "a@b.bg", password: "pw")
        }
    }

    @Test("signing out sends the session's access token, so the server can end it (playerz-ios#1)")
    func signOutNamesTheSession() async throws {
        // The server ends the session the access token names; an anonymous
        // logout revokes nothing and the refresh token stays valid there.
        let persistence = MemoryPersistence()
        let transport = RecordingTransport(["authSignIn": tokensJSON(refresh: "r1")])
        let session = PlayerzSession(baseURL: BASE, persistence: persistence, transport: transport)
        try await session.signIn(email: "a@b.bg", password: "pw")

        try await session.signOut()

        #expect(await transport.header("authLogout") == .some("Bearer access-1"))
        #expect(persistence.peek == nil)
    }

    @Test("signing out when already signed out sends nothing")
    func signOutWithoutASession() async throws {
        let transport = RecordingTransport([:])
        let session = PlayerzSession(baseURL: BASE, persistence: MemoryPersistence(), transport: transport)

        try await session.signOut()

        #expect(await transport.header("authLogout") == nil)
    }

    @Test("a refused refresh ends the session on this phone; a failing one keeps it")
    func refusedRefreshSignsOut() async throws {
        // Owner 2026-12-19: a session past its 30 days kept its dead refresh
        // token, so every call failed and the app showed «Профилът не се
        // зареди» with a retry that could never work.
        let expired = #"""
        {"data":{"tokenType":"Bearer","accessToken":"old","expiresAt":"2020-01-01T00:00:00Z","expiresIn":900,
        "refreshToken":"r1","refreshExpiresAt":"2020-02-01T00:00:00Z"}}
        """#
        for (status, signedIn) in [(401, false), (500, true), (429, true)] {
            let persistence = MemoryPersistence()
            let session = PlayerzSession(
                baseURL: BASE,
                persistence: persistence,
                transport: StubTransport([
                    "authSignIn": .init(status: 200, body: expired),
                    "authRefresh": .init(status: status, body: #"{"error":{"code":"INVALID_REFRESH_TOKEN","message":"Sign in again."}}"#),
                ])
            )
            try await session.signIn(email: "a@b.bg", password: "pw")

            _ = try? await session.client().getMe()

            #expect(await session.isSignedIn == signedIn, "refresh answered \(status)")
            #expect((persistence.peek != nil) == signedIn)
        }
    }

    @Test("signing out clears the Keychain even when the server call fails")
    func signOutIsLocalFirst() async throws {
        // A 500 from logout must not leave a usable token on the device. The
        // user asked to be signed out of THIS phone, and that is the part they
        // cannot fix themselves.
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport([
                "authSignIn": .init(status: 200, body: tokensJSON(refresh: "r1")),
                "authLogout": .init(status: 500, body: #"{"error":{"code":"OOPS","message":"no"}}"#),
            ])
        )
        try await session.signIn(email: "a@b.bg", password: "pw")

        try await session.signOut()

        #expect(await session.isSignedIn == false)
        #expect(persistence.peek == nil)
    }

    @Test("signing out clears the Keychain even with NO CONNECTION")
    func signOutSurvivesAnOfflineServer() async throws {
        // The load-bearing version of the test above. A 500 does not throw —
        // the client returns an undocumented case — so ordering the server call
        // first still happened to work. A dropped connection throws, and if the
        // logout is awaited before the local clear, the throw escapes and the
        // token STAYS ON THE DEVICE after the user asked to be signed out.
        let persistence = MemoryPersistence()
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: FlakyTransport(
                ok: ["authSignIn": tokensJSON(refresh: "r1")],
                offline: ["authLogout"]
            )
        )
        try await session.signIn(email: "a@b.bg", password: "pw")
        #expect(persistence.peek != nil)

        try await session.signOut()

        #expect(await session.isSignedIn == false)
        #expect(persistence.peek == nil, "a token left behind is the one thing the user cannot fix")
    }

    @Test("a restored session is signed in without signing in again")
    func restoresFromPersistence() async throws {
        // Relaunching the app must not ask for a password.
        let persistence = MemoryPersistence(
            Tokens(
                accessToken: "a",
                accessExpiresAt: Date().addingTimeInterval(900),
                refreshToken: "r",
                refreshExpiresAt: Date().addingTimeInterval(86_400)
            )
        )
        let session = PlayerzSession(
            baseURL: BASE,
            persistence: persistence,
            transport: StubTransport([:])
        )

        #expect(await session.isSignedIn)
    }
}

/// Signing out removes this phone's push registration first (playerz-ios#12).
private actor Calls: ClientTransport {
    private let offline: Set<String>
    private(set) var made: [String] = []
    private(set) var unregistered: String?

    init(offline: Set<String> = []) { self.offline = offline }

    struct Offline: Error {}

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        made.append(operationID)
        if offline.contains(operationID) { throw Offline() }
        switch operationID {
        case "authSignIn":
            return (HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]), HTTPBody(tokensJSON(refresh: "r1")))
        case "unregisterDevice":
            unregistered = request.path
            return (HTTPResponse(status: .noContent), nil)
        default:
            return (HTTPResponse(status: .noContent), nil)
        }
    }

    func operations() -> [String] { made }
    func unregisterPath() -> String? { unregistered }
}

@Suite("Signing out stops this phone's pushes (playerz-ios#12)")
struct SignOutUnregistersTests {
    @Test func theDeviceIsRemovedBeforeTheSessionEnds() async throws {
        let calls = Calls()
        let session = PlayerzSession(baseURL: BASE, persistence: MemoryPersistence(), transport: calls)
        try await session.signIn(email: "a@b.bg", password: "pw")

        try await session.signOut(unregistering: "abc123")

        #expect(await calls.operations() == ["authSignIn", "unregisterDevice", "authLogout"])
        #expect(await calls.unregisterPath() == "/devices?deviceToken=abc123")
        #expect(await session.isSignedIn == false)
    }

    @Test func withoutATokenNothingIsUnregistered() async throws {
        let calls = Calls()
        let session = PlayerzSession(baseURL: BASE, persistence: MemoryPersistence(), transport: calls)
        try await session.signIn(email: "a@b.bg", password: "pw")

        try await session.signOut()

        #expect(await calls.operations() == ["authSignIn", "authLogout"])
    }

    @Test func aFailedRemovalDoesNotStopTheSignOut() async throws {
        let calls = Calls(offline: ["unregisterDevice"])
        let session = PlayerzSession(baseURL: BASE, persistence: MemoryPersistence(), transport: calls)
        try await session.signIn(email: "a@b.bg", password: "pw")

        try await session.signOut(unregistering: "abc123")

        #expect(await session.isSignedIn == false)
        #expect(await calls.operations().last == "authLogout")
    }
}
