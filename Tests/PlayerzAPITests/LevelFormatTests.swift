import Foundation
import Testing

@testable import PlayerzAPI

/// A level rounds as on the web: a half goes up, not to the even digit.
@Suite("Level format")
struct LevelFormatTests {
    private let bg = Locale(identifier: "bg")

    @Test("a half rounds up, as the web's Intl.NumberFormat does", arguments: [
        (5.25, "5,3"), (4.45, "4,5"), (2.05, "2,1"), (4.2, "4,2"), (7.0, "7,0"),
    ])
    func halfUp(level: Double, shown: String) {
        #expect(LevelFormat.shown(level, locale: bg) == shown)
    }

    @Test("English uses a point")
    func english() {
        #expect(LevelFormat.shown(5.25, locale: Locale(identifier: "en")) == "5.3")
    }
}
