import CoreGraphics
import Foundation
import ImageIO
import OpenAPIRuntime

/// The player's own profile picture (projectZ#668): made ready on the phone,
/// uploaded (`PUT /me/avatar`) or removed (`DELETE /me/avatar`).
///
/// The server takes JPEG, PNG or WebP and refuses HEIC, which is what an
/// iPhone's camera writes. So every picked picture is redrawn here as a JPEG
/// first: turned upright, cut to a centred square, at most `maxSide` a side,
/// with none of the original's metadata (no GPS goes out). The server then
/// keeps its own 256 px WebP of it.
public enum MyAvatar {
    /// The longest side sent. Twice what the server keeps, so its own
    /// downscale still has detail to work with; a few hundred KB at most.
    public static let maxSide = 512

    /// A square JPEG of `data`, or nil when ImageIO cannot read it.
    ///
    /// Any picture ImageIO decodes (HEIC, JPEG, PNG, WebP…), turned upright
    /// by its EXIF orientation, centre-cropped, never enlarged. Transparency
    /// goes to white: JPEG has none, and black behind a logo reads as a hole.
    public static func squareJPEG(_ data: Data, maxSide: Int = maxSide, quality: Double = 0.85) -> Data? {
        guard maxSide > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { return nil }

        // Decode no larger than needed: the SHORT side at `maxSide` (or as it
        // is, when smaller), which is what the square keeps. A 48 MP photo
        // never sits in memory whole.
        let short = min(width, height), long = max(width, height)
        let keep = min(maxSide, short)
        let longSide = Int((Double(long) * Double(keep) / Double(short)).rounded(.up))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(longSide, 1),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let upright = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let cut = cropRect(width: upright.width, height: upright.height)
        guard let square = upright.cropping(to: cut) else { return nil }
        let side = min(maxSide, square.width)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        context.interpolationQuality = .high
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.draw(square, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let drawn = context.makeImage() else { return nil }

        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, "public.jpeg" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(
            destination, drawn,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    /// The centred square of a `width` × `height` picture, in its pixels.
    public static func cropRect(width: Int, height: Int) -> CGRect {
        let side = min(width, height)
        return CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
    }

    /// Sends `jpeg` as the picture: multipart, the file under `file`. The
    /// part needs a file name: without one the server's form parser reads
    /// it as text, not a file, and refuses it as `UNSUPPORTED_TYPE`.
    public static func upload(_ jpeg: Data, with client: Client) async -> Outcome {
        let part = OpenAPIRuntime.MultipartPart(
            payload: Operations.uploadMyAvatar.Input.Body.multipartFormPayload.filePayload(body: .init(jpeg)),
            filename: "avatar.jpg"
        )
        do {
            switch try await client.uploadMyAvatar(body: .multipartForm([.file(part)])) {
            case let .ok(ok): return .saved(avatarUrl: try ok.body.json.data.avatarUrl)
            case let .badRequest(refused): return .refused(refusal(try? refused.body.json.error))
            case let .tooManyRequests(refused): return .refused(refusal(try? refused.body.json.error))
            case let .serviceUnavailable(refused): return .refused(refusal(try? refused.body.json.error))
            default: return .refused(.failed)
            }
        } catch {
            return .refused(.failed)
        }
    }

    /// Takes the picture away: the initials show, and no sign-in brings the
    /// provider's picture back.
    public static func remove(with client: Client) async -> Outcome {
        do {
            switch try await client.removeMyAvatar() {
            case let .ok(ok): return .saved(avatarUrl: try ok.body.json.data.avatarUrl)
            case let .tooManyRequests(refused): return .refused(refusal(try? refused.body.json.error))
            default: return .refused(.failed)
            }
        } catch {
            return .refused(.failed)
        }
    }

    /// What came of an upload or a removal.
    public enum Outcome: Sendable, Equatable {
        /// The picture as `Me.avatarUrl` now says; nil for the initials.
        case saved(avatarUrl: String?)
        case refused(Refusal)
    }

    /// Why a picture was not saved: `PICTURE_REFUSED`'s `details.reason`,
    /// or the code itself; `failed` for anything else, offline included.
    public enum Refusal: String, Sendable, Equatable, CaseIterable {
        case empty = "EMPTY"
        case tooLarge = "TOO_LARGE"
        case unsupportedType = "UNSUPPORTED_TYPE"
        case tooManyPixels = "TOO_MANY_PIXELS"
        case unreadable = "UNREADABLE"
        case mediaNotConfigured = "MEDIA_NOT_CONFIGURED"
        case rateLimited = "RATE_LIMITED"
        case failed = "FAILED"
    }

    /// A refusal's code and reason, as a `Refusal`. A `PICTURE_REFUSED`
    /// with a reason this build does not know is `unreadable`, as the web
    /// reads it: the file was not taken, and another one may be.
    /// What `PICTURE_REFUSED`'s `details.reason` can say.
    private static let reasons: Set<Refusal> = [.empty, .tooLarge, .unsupportedType, .tooManyPixels, .unreadable]

    static func refusal(_ error: Components.Schemas._Error.errorPayload?) -> Refusal {
        switch error?.code {
        case "PICTURE_REFUSED":
            let reason = error?.details?.additionalProperties.value["reason"] as? String
            if let known = reason.flatMap(Refusal.init(rawValue:)), Self.reasons.contains(known) { return known }
            return .unreadable
        case "MEDIA_NOT_CONFIGURED": return .mediaNotConfigured
        case "RATE_LIMITED": return .rateLimited
        default: return .failed
        }
    }
}
