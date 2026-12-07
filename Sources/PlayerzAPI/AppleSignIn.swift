import CryptoKit
import Foundation

/// What Apple's sheet hands back, as `PlayerzSession.signIn(apple:)` sends it.
public struct AppleCredential: Sendable, Equatable {
    public let identityToken: String
    /// The RAW nonce: Apple was given its hash (`AppleNonce.hashed`).
    public let nonce: String
    /// Only at the first authorisation; Apple never puts the name in the token.
    public let givenName: String?
    public let familyName: String?

    public init(identityToken: String, nonce: String, givenName: String?, familyName: String?) {
        self.identityToken = identityToken
        self.nonce = nonce
        self.givenName = givenName?.isEmpty == true ? nil : givenName
        self.familyName = familyName?.isEmpty == true ? nil : familyName
    }
}

/// The nonce of one Sign in with Apple request (projectZ#442), as agrent-ios
/// makes it (agrent-ios#193): a fresh random value per attempt, its SHA-256 to
/// Apple, which puts it in the identity token, and the raw value to the
/// server, which compares. A retry is a new request with a new nonce.
public enum AppleNonce {
    /// 32 random bytes as lowercase hex, from the system's secure generator.
    public static func make() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }

    /// What Apple is given: SHA-256, lowercase hex, as the server computes it
    /// (`createHash('sha256').update(nonce).digest('hex')`).
    public static func hashed(_ raw: String) -> String {
        SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
