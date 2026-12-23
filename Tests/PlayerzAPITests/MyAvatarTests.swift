import CoreGraphics
import Foundation
import HTTPTypes
import ImageIO
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Answers each operation with a canned status and body, and keeps the last
/// request with its body, so a test can read what went over the wire.
private actor Wire: ClientTransport {
    private let replies: [String: (Int, String)]
    private(set) var request: HTTPRequest?
    private(set) var body = Data()

    init(_ replies: [String: (Int, String)]) { self.replies = replies }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        self.request = request
        if let body { self.body = try await Data(collecting: body, upTo: 16 * 1024 * 1024) }
        guard let (status, json) = replies[operationID] else { return (HTTPResponse(status: .notFound), nil) }
        return (
            HTTPResponse(status: .init(code: status), headerFields: [.contentType: "application/json"]),
            HTTPBody(json)
        )
    }
}

private func client(_ wire: Wire) -> Client {
    Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: wire)
}

/// The server's refusal envelope, as `ProfilePictureError` writes it.
private func refused(_ code: String, reason: String? = nil) -> String {
    let details = reason.map { #","details":{"reason":"\#($0)"}"# } ?? ""
    return #"{"error":{"code":"\#(code)","message":"m","requestId":"r"\#(details)}}"#
}

@Suite("The player's own picture (projectZ#668)")
struct MyAvatarTests {
    // MARK: - The request

    @Test func theUploadIsMultipartWithTheFileUnderFile() async throws {
        let wire = Wire(["uploadMyAvatar": (200, #"{"data":{"avatarUrl":"https://cdn.test/avatars/u1/upload-0123.webp"}}"#)])
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46])
        let outcome = await MyAvatar.upload(jpeg, with: client(wire))
        #expect(outcome == .saved(avatarUrl: "https://cdn.test/avatars/u1/upload-0123.webp"))

        let request = try #require(await wire.request)
        #expect(request.method == .put)
        #expect(request.path == "/me/avatar")
        let type = try #require(request.headerFields[.contentType])
        #expect(type.hasPrefix("multipart/form-data; boundary="))
        let boundary = String(type.split(separator: "=", maxSplits: 1)[1])

        let body = await wire.body
        let text = String(decoding: body, as: UTF8.self)
        // One part, named `file`, WITH a file name: without one the server's
        // form parser reads the part as text and refuses it.
        #expect(text.hasPrefix("--\(boundary)\r\n"))
        #expect(text.contains(#"content-disposition: form-data; filename="avatar.jpg"; name="file""#)
            || text.contains(#"content-disposition: form-data; name="file"; filename="avatar.jpg""#))
        #expect(text.components(separatedBy: "--\(boundary)\r\n").count == 2)
        // Closed by the final boundary (the runtime adds blank lines after it).
        #expect(text.trimmingCharacters(in: .newlines).hasSuffix("--\(boundary)--"))
        // The part's own type is the generator's default for a string, not
        // image/jpeg: the server goes by the file's first bytes, never by it.
        #expect(text.contains("content-length: \(jpeg.count)\r\n"))
        // The bytes themselves, untouched, after the part's headers.
        #expect(body.range(of: Data("\r\n\r\n".utf8) + jpeg + Data("\r\n--\(boundary)--".utf8)) != nil)
    }

    @Test func removingIsADeleteThatAnswersNull() async throws {
        let wire = Wire(["removeMyAvatar": (200, #"{"data":{"avatarUrl":null}}"#)])
        #expect(await MyAvatar.remove(with: client(wire)) == .saved(avatarUrl: nil))
        let request = try #require(await wire.request)
        #expect(request.method == .delete)
        #expect(request.path == "/me/avatar")
    }

    @Test func aReportOfAPictureNamesThePlayer() async throws {
        let wire = Wire(["reportPlayerAvatar": (201, #"{"data":{"reported":true}}"#)])
        let response = try await client(wire).reportPlayerAvatar(
            path: .init(id: "u2"),
            body: .json(.init(reason: .inappropriate, details: "не е той"))
        )
        #expect(try response.created.body.json.data.reported == true)
        let request = try #require(await wire.request)
        #expect(request.method == .post)
        #expect(request.path == "/players/u2/avatar/report")
        let sent = try JSONSerialization.jsonObject(with: await wire.body) as? [String: String]
        #expect(sent == ["reason": "inappropriate", "details": "не е той"])
    }

    // MARK: - The refusals

    @Test(arguments: [
        (400, refused("PICTURE_REFUSED", reason: "EMPTY"), MyAvatar.Refusal.empty),
        (400, refused("PICTURE_REFUSED", reason: "TOO_LARGE"), .tooLarge),
        (400, refused("PICTURE_REFUSED", reason: "UNSUPPORTED_TYPE"), .unsupportedType),
        (400, refused("PICTURE_REFUSED", reason: "TOO_MANY_PIXELS"), .tooManyPixels),
        (400, refused("PICTURE_REFUSED", reason: "UNREADABLE"), .unreadable),
        // A reason this build does not know yet: the file was not taken.
        (400, refused("PICTURE_REFUSED", reason: "SOMETHING_NEW"), .unreadable),
        (400, refused("PICTURE_REFUSED"), .unreadable),
        (429, refused("RATE_LIMITED"), .rateLimited),
        (503, refused("MEDIA_NOT_CONFIGURED"), .mediaNotConfigured),
        (401, refused("UNAUTHORIZED"), .failed),
        (500, refused("INTERNAL"), .failed),
    ])
    func refusalsDecode(status: Int, json: String, expected: MyAvatar.Refusal) async {
        let wire = Wire(["uploadMyAvatar": (status, json)])
        #expect(await MyAvatar.upload(Data([0xFF, 0xD8]), with: client(wire)) == .refused(expected))
    }

    @Test func offlineIsFailed() async {
        struct Offline: ClientTransport {
            func send(_: HTTPRequest, body _: HTTPBody?, baseURL _: URL, operationID _: String) async throws
                -> (HTTPResponse, HTTPBody?) { throw URLError(.notConnectedToInternet) }
        }
        let c = Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: Offline())
        #expect(await MyAvatar.upload(Data([0xFF]), with: c) == .refused(.failed))
        #expect(await MyAvatar.remove(with: c) == .refused(.failed))
    }

    // MARK: - The new fields

    @Test func aGameChatCarriesItsClubsLogo() async throws {
        let wire = Wire(["listMyConversations": (200, CONVERSATIONS)])
        let page = try await client(wire).listMyConversations(.init()).ok.body.json.data
        #expect(page.items.count == 4)
        guard case let .case3(withLogo) = page.items[0].counterpart,
              case let .case3(noLogo) = page.items[1].counterpart,
              case let .case3(olderServer) = page.items[2].counterpart,
              case let .case2(club) = page.items[3].counterpart
        else {
            Issue.record("three game chats and a club, in that order")
            return
        }
        #expect(withLogo.logoUrl == "https://cdn.test/alfa.webp")
        #expect(withLogo.members == 3)
        #expect(noLogo.logoUrl == nil)
        // Left out by a server from before #668: still a game chat.
        #expect(olderServer.logoUrl == nil)
        #expect(club.logoUrl == "https://cdn.test/beta.webp")
    }

    // MARK: - The picture made ready

    @Test func aLandscapePictureBecomesACentredSquare() throws {
        // Left third red, middle blue, right third red: the square keeps the middle.
        let png = try picture(width: 1200, height: 800, type: "public.png") { context in
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
            context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: 200, y: 0, width: 800, height: 800))
        }
        let jpeg = try #require(MyAvatar.squareJPEG(png))
        #expect(jpeg.starts(with: [0xFF, 0xD8, 0xFF]))
        let image = try decode(jpeg)
        #expect(image.width == 512 && image.height == 512)
        // Its edges are the blue middle, not the red sides.
        let (r, _, b) = try pixel(image, x: 2, y: 256)
        #expect(b > 200 && r < 60)
        let (r2, _, b2) = try pixel(image, x: 509, y: 256)
        #expect(b2 > 200 && r2 < 60)
    }

    @Test func aSmallPictureIsNeverEnlarged() throws {
        let png = try picture(width: 300, height: 200, type: "public.png") { _ in }
        let image = try decode(try #require(MyAvatar.squareJPEG(png)))
        #expect(image.width == 200 && image.height == 200)
    }

    @Test func aRotatedPhotoComesOutUprightAndWithoutItsMetadata() throws {
        // Stored 400 × 200, top half green; EXIF 6 says "turn it a quarter
        // clockwise", so upright it is 200 × 400 with green on the RIGHT.
        let jpeg = try picture(
            width: 400, height: 200, type: "public.jpeg",
            properties: [
                kCGImagePropertyOrientation: 6,
                kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 42.69, kCGImagePropertyGPSLongitude: 23.32],
            ]
        ) { context in
            context.setFillColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 100, width: 400, height: 100)) // CG's y is up: the top half
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 100))
        }
        let out = try #require(MyAvatar.squareJPEG(jpeg))
        let image = try decode(out)
        #expect(image.width == 200 && image.height == 200)
        let (_, gLeft, _) = try pixel(image, x: 20, y: 100)
        let (_, gRight, _) = try pixel(image, x: 180, y: 100)
        #expect(gRight > 200 && gLeft < 60)

        let source = try #require(CGImageSourceCreateWithData(out as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect((properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
    }

    @Test func notAPictureIsNil() {
        #expect(MyAvatar.squareJPEG(Data("not a picture".utf8)) == nil)
        #expect(MyAvatar.squareJPEG(Data()) == nil)
    }

    @Test func theCropIsCentred() {
        #expect(MyAvatar.cropRect(width: 1200, height: 800) == CGRect(x: 200, y: 0, width: 800, height: 800))
        #expect(MyAvatar.cropRect(width: 300, height: 501) == CGRect(x: 0, y: 100, width: 300, height: 300))
        #expect(MyAvatar.cropRect(width: 64, height: 64) == CGRect(x: 0, y: 0, width: 64, height: 64))
    }
}

// MARK: - Pictures to test with

private struct Unmade: Error {}

private func picture(
    width: Int, height: Int, type: String, properties: [CFString: Any] = [:],
    draw: (CGContext) -> Void
) throws -> Data {
    guard let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { throw Unmade() }
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    draw(context)
    guard let image = context.makeImage() else { throw Unmade() }
    let out = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, type as CFString, 1, nil)
    else { throw Unmade() }
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw Unmade() }
    return out as Data
}

private func decode(_ data: Data) throws -> CGImage {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw Unmade() }
    return image
}

/// One pixel as 0–255 RGB, `y` from the top.
private func pixel(_ image: CGImage, x: Int, y: Int) throws -> (Int, Int, Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    guard let context = CGContext(
        data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { throw Unmade() }
    context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
}

/// `GET /me/conversations`: a game chat at a club with a logo, one at a club
/// without, one from a server before #668 (no `logoUrl` at all), and a club.
private let CONVERSATIONS = #"""
{"data":{"items":[
{"id":"g1","kind":"game","counterpart":{"kind":"game","gameId":"gm1","bookingId":"b1","venueName":"Алфа Кортове","sport":"PADEL","startTs":"2026-12-23T16:00:00.000Z","endTs":"2026-12-23T17:00:00.000Z","timezone":"Europe/Sofia","members":3,"logoUrl":"https://cdn.test/alfa.webp"},"state":"active","lastMessage":null,"lastMessageAt":"2026-12-22T10:00:00.000Z","unreadCount":0},
{"id":"g2","kind":"game","counterpart":{"kind":"game","gameId":"gm2","bookingId":"b2","venueName":"Бета","sport":"TENNIS","startTs":"2026-12-24T16:00:00.000Z","endTs":"2026-12-24T17:00:00.000Z","timezone":"Europe/Sofia","members":2,"logoUrl":null},"state":"active","lastMessage":null,"lastMessageAt":"2026-12-22T09:00:00.000Z","unreadCount":1},
{"id":"g3","kind":"game","counterpart":{"kind":"game","gameId":"gm3","bookingId":"b3","venueName":"Гама","sport":"PADEL","startTs":"2026-12-25T16:00:00.000Z","endTs":"2026-12-25T17:00:00.000Z","timezone":"Europe/Sofia","members":4},"state":"active","lastMessage":null,"lastMessageAt":"2026-12-22T08:00:00.000Z","unreadCount":0},
{"id":"c1","kind":"club","counterpart":{"kind":"club","clubId":"cl1","slug":"beta","name":"Бета","logoUrl":"https://cdn.test/beta.webp"},"state":"active","lastMessage":null,"lastMessageAt":"2026-12-22T07:00:00.000Z","unreadCount":0}
],"nextCursor":null}}
"""#
