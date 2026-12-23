import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Answers `getAppConfig`, and keeps the token each read came with.
private actor Config: ClientTransport {
    private let reply: @Sendable (_ authorization: String?) -> (Int, String)
    private(set) var authorizations: [String?] = []

    init(_ status: Int, _ body: String) { reply = { _ in (status, body) } }

    /// A different answer with a token than without one.
    init(signedIn: (Int, String), signedOut: (Int, String)) {
        reply = { $0 == nil ? signedOut : signedIn }
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        if operationID == "authSignIn" {
            let tokens = #"{"data":{"tokenType":"Bearer","accessToken":"access-1","expiresAt":"2030-01-01T00:00:00Z","expiresIn":900,"refreshToken":"r1","refreshExpiresAt":"2030-02-01T00:00:00Z"}}"#
            return (HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]), HTTPBody(tokens))
        }
        let authorization = request.headerFields[.authorization]
        authorizations.append(authorization)
        let (status, json) = reply(authorization)
        return (
            HTTPResponse(status: .init(code: status), headerFields: [.contentType: "application/json"]),
            HTTPBody(json)
        )
    }

    func sentTokens() -> [String?] { authorizations }
}

@Suite("Module switches (playerz-ios#16)")
struct ModulesTests {
    private func session(_ transport: Config) -> PlayerzSession {
        PlayerzSession(baseURL: URL(string: "https://playerz.test")!, persistence: MemoryPersistence(), transport: transport)
    }

    @Test func productionsSwitchesAreRead() async throws {
        // As production answered on 2026-10-20.
        let body = #"{"data":{"modules":{"openPlay":true,"messaging":true,"coaches":false,"ranking":false}}}"#
        let modules = try #require(await session(Config(200, body)).modules())
        #expect(modules == Modules(openPlay: true, messaging: true, coaches: false, ranking: false))
    }

    /// projectZ#708: the server will add an `assistant` flag, and later other
    /// keys, to this answer. An installed build has to keep reading its
    /// modules rather than fail the whole answer and fall back to `.unknown`.
    @Test func keysThisBuildDoesNotKnowAreIgnored() async throws {
        let body = #"""
            {"data":{"assistant":true,"later":{"nested":[1,"two",null]},
            "modules":{"openPlay":false,"messaging":true,"coaches":true,"ranking":false,"tournaments":true}},
            "meta":{"version":2}}
            """#
        let modules = try #require(await session(Config(200, body)).modules())
        #expect(modules == Modules(openPlay: false, messaging: true, coaches: true, ranking: false))
    }

    private static let switches = #"{"openPlay":true,"messaging":true,"coaches":true,"ranking":true}"#

    private func signedIn(_ transport: Config) async throws -> PlayerzSession {
        let s = session(transport)
        try await s.signIn(email: "ivan@playerz.test", password: "pw")
        return s
    }

    /// playerz-ios#151: the flag is per caller, so signed in the read carries
    /// the token, and the flag is what the server said to THIS account.
    @Test func signedInTheConfigIsReadWithTheToken() async throws {
        let transport = Config(200, #"{"data":{"modules":\#(Self.switches),"assistant":true}}"#)
        let config = try #require(await signedIn(transport).config())
        #expect(await transport.sentTokens() == ["Bearer access-1"])
        #expect(config == AppConfig(modules: .unknown, assistant: true))
    }

    @Test func signedOutItIsReadWithoutOne() async throws {
        let transport = Config(200, #"{"data":{"modules":\#(Self.switches),"assistant":false}}"#)
        let config = try #require(await session(transport).config())
        #expect(await transport.sentTokens() == [nil])
        #expect(config.assistant == false)
    }

    /// A 401 on /config must not take the switches away, nor the session:
    /// they are asked again without the token, and the flag from that answer
    /// (always false signed out) is not taken as this account's.
    @Test func aRefusedReadWithTheTokenFallsBackToTheAnonymousOne() async throws {
        let transport = Config(
            signedIn: (401, #"{"error":{"code":"UNAUTHORIZED","message":"no"}}"#),
            signedOut: (200, #"{"data":{"modules":{"openPlay":false,"messaging":true,"coaches":false,"ranking":false},"assistant":false}}"#)
        )
        let s = try await signedIn(transport)
        let config = try #require(await s.config())
        #expect(await transport.sentTokens() == ["Bearer access-1", nil])
        #expect(config.modules == Modules(openPlay: false, messaging: true, coaches: false, ranking: false))
        #expect(config.assistant == nil, "unknown: the app asks the old way")
        #expect(await s.isSignedIn, "a 401 on /config signs nobody out")
        #expect(await s.modules() == config.modules)
    }

    /// A server deployed before projectZ#708 sends no flag: the modules are
    /// still read, and the flag is unknown rather than false.
    @Test func aServerWithoutTheFlagLeavesItUnknown() async throws {
        let transport = Config(200, #"{"data":{"modules":\#(Self.switches)}}"#)
        let config = try #require(await signedIn(transport).config())
        #expect(config == AppConfig(modules: .unknown, assistant: nil))
    }

    @Test func aServerThatCannotSayGivesNothingToActOn() async throws {
        #expect(await session(Config(500, #"{"error":{"code":"INTERNAL","message":"no"}}"#)).modules() == nil)
        #expect(await session(Config(200, #"{"data":{}}"#)).modules() == nil)
    }
}
