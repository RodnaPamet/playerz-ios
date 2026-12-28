import Testing

@testable import PlayerzAPI

/// «12-и в България» (projectZ#795): the web's `bg-ordinal.test.ts` cases,
/// so the phone writes every place as the web does.
@Suite("Place ordinals")
struct PlaceOrdinalTests {
    @Test("the ending after the digits, as the web's bgOrdinalSuffix", arguments: [
        (1, "vi"), (2, "ri"), (3, "ti"), (4, "ti"), (5, "other"), (6, "other"),
        (7, "mi"), (8, "mi"), (9, "other"), (10, "other"), (11, "other"), (12, "other"),
        (17, "other"), (20, "other"), (21, "vi"), (22, "ri"), (23, "ti"), (27, "mi"),
        (100, "ten"), (101, "vi"), (110, "other"), (111, "other"), (300, "ten"),
        (1000, "den"), (1100, "ten"), (2000, "den"), (1_000_000, "en"),
    ])
    func suffix(n: Int, key: String) {
        #expect(PlaceOrdinal.bulgarianSuffix(n).rawValue == key)
    }

    @Test("written in Bulgarian", arguments: [
        (1, "1-ви"), (2, "2-ри"), (3, "3-ти"), (4, "4-ти"), (5, "5-и"), (7, "7-ми"),
        (8, "8-ми"), (12, "12-и"), (20, "20-и"), (21, "21-ви"), (100, "100-тен"),
        (101, "101-ви"), (110, "110-и"), (1000, "1000-ден"), (1100, "1100-тен"),
        (1_000_000, "1000000-ен"),
    ])
    func bulgarian(n: Int, shown: String) {
        #expect(PlaceOrdinal.bulgarian(n) == shown)
        #expect(PlaceOrdinal.written(n, language: .bg) == shown)
    }

    @Test("written in English", arguments: [
        (1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"),
        (13, "13th"), (21, "21st"), (22, "22nd"), (23, "23rd"), (100, "100th"),
        (101, "101st"), (111, "111th"), (112, "112th"),
    ])
    func english(n: Int, shown: String) {
        #expect(PlaceOrdinal.english(n) == shown)
        #expect(PlaceOrdinal.written(n, language: .en) == shown)
    }
}
