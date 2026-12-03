import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// The drills' animations (playerz-ios#130): the Swift sampler against the
/// golden samples projectZ writes from `src/lib/drills/motion.ts`
/// (`scripts/drills/fixtures`, copied into Fixtures/drills), and the drills
/// endpoint's JSON as the local server answered it.
///
/// Every number within 1e-6, every other value exactly. The fixtures round
/// to 1e-6, so they sit up to 5e-7 from the exact value: never tighten this.
@Suite("DrillMotion: playerz-figure/1")
struct DrillMotionTests {
    static let tolerance = 1e-6

    static let sampleFiles = ["contract.samples.json", "FOOTBALL.samples.json", "TENNIS.samples.json"]

    // MARK: - The golden samples

    @Test("every sample of every animation matches the server's sampler", arguments: sampleFiles)
    func goldenSamples(file: String) throws {
        let fixture = try JSONDecoder().decode(SampleFile.self, from: Fixture.data(file))
        #expect(fixture.format == DrillMotion.format)
        #expect(fixture.drills.isEmpty == false)
        var numbers = 0
        for drill in fixture.drills {
            // k = 0…8 of duration/8 and 0.37 · duration.
            #expect(drill.samples.count == 10, "\(drill.id)")
            for sample in drill.samples {
                let frame = DrillMotion.sample(drill.animation, at: sample.at)
                var found: [String] = []
                compare(try JSON(encoding: frame), sample.frame, at: "\(drill.id)@\(sample.at)", into: &found, numbers: &numbers)
                #expect(found.isEmpty, "\(found.prefix(8).joined(separator: "\n"))")
            }
        }
        // Not vacuous: every sample holds dozens of joints.
        #expect(numbers > 500 * fixture.drills.count)
    }

    /// Written from motion.ts for the branches the drills and the contract
    /// leave out: a figure turning (facing through 0, a far-hand racket and
    /// its axis squeezed), a figure and balls with only two keys, a racket
    /// layer back to the hand's default, a ball hidden all loop, an arc with
    /// an easing, and times before the loop, past it and on its end.
    @Test("the sampler's other branches match the server's too")
    func edgeSamples() throws {
        let fixture = try JSONDecoder().decode(SampleFile.self, from: Fixture.data("edges.samples.json"))
        let drill = try #require(fixture.drills.first)
        let animation = drill.animation
        try #require(animation.figures.count == 2 && animation.figures[1].keys.count == 2)
        try #require(animation.balls.allSatisfy { $0.keys.count == 2 })
        // Facing goes through 0 between the keys: the samples catch a turn.
        try #require(drill.samples.contains { sample in
            let facing = DrillMotion.sample(animation, at: sample.at).figures[0].facing
            return abs(facing) < 0.9
        })
        #expect(drill.samples.contains { $0.at < 0 } && drill.samples.contains { $0.at > animation.duration })
        var numbers = 0
        for sample in drill.samples {
            var found: [String] = []
            compare(try JSON(encoding: DrillMotion.sample(animation, at: sample.at)), sample.frame, at: "\(drill.id)@\(sample.at)", into: &found, numbers: &numbers)
            #expect(found.isEmpty, "\(found.prefix(8).joined(separator: "\n"))")
        }
        #expect(numbers > 500)
        // The generated client reads it to the same model.
        let generated = try #require(try JSONDecoder().decode(GeneratedFile.self, from: Fixture.data("edges.samples.json")).drills.first)
        #expect(try DrillMotion.Animation(generated.animation) == animation)
    }

    @Test("the generated client's animation converts to the same model", arguments: sampleFiles)
    func converter(file: String) throws {
        let data = try Fixture.data(file)
        let generated = try JSONDecoder().decode(GeneratedFile.self, from: data)
        let model = try JSONDecoder().decode(SampleFile.self, from: data)
        for (api, direct) in zip(generated.drills, model.drills) {
            let converted = try DrillMotion.Animation(api.animation)
            #expect(converted == direct.animation, "\(direct.id)")
        }
    }

    @Test("the model's JSON round-trips", arguments: sampleFiles)
    func roundTrip(file: String) throws {
        let model = try JSONDecoder().decode(SampleFile.self, from: Fixture.data(file))
        for drill in model.drills {
            let again = try JSONDecoder().decode(DrillMotion.Animation.self, from: JSONEncoder().encode(drill.animation))
            #expect(again == drill.animation, "\(drill.id)")
        }
    }

    // MARK: - The contract's rules, one by one

    @Test("time folds into the loop exactly as the contract says")
    func loopTime() {
        #expect(DrillMotion.loopTime(duration: 4, 0) == 0)
        #expect(DrillMotion.loopTime(duration: 4, 1.5) == 1.5)
        #expect(DrillMotion.loopTime(duration: 4, 4) == 0)
        #expect(DrillMotion.loopTime(duration: 4, 9) == 1)
        #expect(DrillMotion.loopTime(duration: 4, -1) == 3)
        #expect(DrillMotion.loopTime(duration: 4, -8) == 0)
        // A tiny negative t rounds up to the duration itself: the start again.
        #expect(DrillMotion.loopTime(duration: 4, -1e-17) == 0)
        // −0 comes out as 0.
        #expect(DrillMotion.loopTime(duration: 4, -0.0).sign == .plus)
        #expect(DrillMotion.loopTime(duration: 4, .nan) == 0)
        #expect(DrillMotion.loopTime(duration: 4, .infinity) == 0)
        #expect(DrillMotion.loopTime(duration: 0, 2) == 0)
    }

    @Test("the easings")
    func easings() {
        #expect(DrillMotion.ease(nil, 0.25) == 0.25)
        #expect(DrillMotion.ease(.linear, 0.25) == 0.25)
        #expect(DrillMotion.ease(.in, 0.5) == 0.25)
        #expect(DrillMotion.ease(.out, 0.5) == 0.75)
        #expect(DrillMotion.ease(.inOut, 0.25) == 0.15625)
        for kind in DrillMotion.Ease.allCases {
            #expect(DrillMotion.ease(kind, 0) == 0)
            #expect(DrillMotion.ease(kind, 1) == 1)
        }
    }

    @Test("the poster: the animation's, else 0.4 of the loop, not rounded")
    func poster() throws {
        let contract = try Self.contract()
        #expect(contract.posterTime == 1.25)
        var none = contract
        none.poster = nil
        #expect(none.posterTime == 0.4 * 4)
        none.duration = 4.9
        #expect(none.posterTime == 0.4 * 4.9)
    }

    @Test("a racket's layer: the hand's default, a key's own from that key on")
    func racketLayer() throws {
        #expect(DrillMotion.defaultRacketFront(nil))
        #expect(DrillMotion.defaultRacketFront(.near))
        #expect(DrillMotion.defaultRacketFront(.far) == false)
        let contract = try Self.contract()
        let player = contract.figures[0], partner = contract.figures[1]
        // The player's key at 1 s says behind, its key at 3 s in front.
        #expect(DrillMotion.racketFront(player, at: 0.999))
        #expect(DrillMotion.racketFront(player, at: 1) == false)
        #expect(DrillMotion.racketFront(player, at: 3))
        // The far-hand partner is behind by default, in front from 0.5 s to 1.48 s.
        #expect(DrillMotion.racketFront(partner, at: 0) == false)
        #expect(DrillMotion.racketFront(partner, at: 0.5))
        #expect(DrillMotion.racketFront(partner, at: 1.48) == false)
    }

    @Test("standing straight: the pelvis at 0.91, the soles on the ground")
    func standing() {
        let pose = DrillMotion.Pose(
            x: 2, y: DrillMotion.standingPelvisY, facing: -1, torso: 0, head: 0,
            nearUpperArm: 0, nearForearm: 0, farUpperArm: 0, farForearm: 0,
            nearThigh: 0, nearShin: 0, nearFoot: 90, farThigh: 0, farShin: 0, farFoot: 90, racket: nil
        )
        let joints = DrillMotion.forwardKinematics(pose)
        #expect(abs(joints.nearAnkle.y - DrillMotion.Rig.sole) < 1e-12)
        // Facing left, the toes point left.
        #expect(abs(joints.nearToe.x - (2 - DrillMotion.Rig.toe)) < 1e-12)
        #expect(abs(joints.head.y - (0.91 + 0.52 + 0.17)) < 1e-12)
        #expect(joints.racket == nil)
    }

    @Test("the step on show follows the cues, round the loop")
    func cues() throws {
        let football = try #require(
            try Self.drills("FOOTBALL.samples.json").first { $0.id == "fb-wall-pass" }?.animation
        )
        // fb-wall-pass: step 0 from 0, 1 from 0.4, 2 from 3.1002; 4.9 s a loop.
        #expect(DrillMotion.step(football, at: 0) == 0)
        #expect(DrillMotion.step(football, at: 0.4) == 1)
        #expect(DrillMotion.step(football, at: 3.1) == 1)
        #expect(DrillMotion.step(football, at: 3.1002) == 2)
        #expect(DrillMotion.step(football, at: 4.9 + 0.5) == 1)
        let toNext = try #require(DrillMotion.untilNextCue(football, after: 0.1))
        #expect(abs(toNext - 0.3) < 1e-12)
        let roundTheLoop = try #require(DrillMotion.untilNextCue(football, after: 4))
        #expect(abs(roundTheLoop - 0.9) < 1e-12)
        // Without cues there is no step.
        let contract = try Self.contract()
        #expect(DrillMotion.step(contract, at: 1) == nil)
        #expect(DrillMotion.untilNextCue(contract, after: 1) == nil)
    }

    @Test("the clock: pausing keeps the frame, a new speed keeps it too")
    func clock() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var clock = DrillMotion.Clock(at: 1.25, playing: true, now: start)
        #expect(clock.time(at: start) == 1.25)
        #expect(clock.time(at: start + 2) == 3.25)
        clock.pause(at: start + 2)
        #expect(clock.playing == false)
        #expect(clock.time(at: start + 10) == 3.25)
        clock.play(at: start + 10)
        #expect(clock.time(at: start + 11) == 4.25)
        clock.setSpeed(0.5, at: start + 11)
        #expect(clock.time(at: start + 11) == 4.25)
        #expect(clock.time(at: start + 13) == 5.25)
        // Still, under Reduce Motion: the poster, whatever the time.
        let still = DrillMotion.Clock(at: 1.25, playing: false, now: start)
        #expect(still.time(at: start + 100) == 1.25)
    }

    @Test("a figure or a ball without keys is refused, not drawn")
    func noKeys() {
        #expect(throws: DrillMotion.Problem.self) {
            try DrillMotion.Figure(role: .player, racket: false, keys: [])
        }
        #expect(throws: DrillMotion.Problem.self) {
            try DrillMotion.Ball(kind: .tennis, keys: [])
        }
        let json = #"{"format":"playerz-figure/1","duration":3,"view":[0,6],"surface":"grass","props":[],"figures":[{"role":"player","racket":false,"keys":[]}],"balls":[]}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(DrillMotion.Animation.self, from: Data(json.utf8))
        }
        let newer = #"{"format":"playerz-figure/2","duration":3,"view":[0,6],"surface":"grass","props":[],"figures":[],"balls":[]}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(DrillMotion.Animation.self, from: Data(newer.utf8))
        }
    }

    // MARK: - The spec

    @Test("the model's values are the spec's, value for value")
    func enumsMatchTheSpec() throws {
        let schemas = try Fixture.specSchemas()
        func values(_ schema: String, _ property: String? = nil) throws -> [String] {
            var node = try #require(schemas[schema] as? [String: Any], "\(schema)")
            if let property {
                let properties = try #require(node["properties"] as? [String: Any])
                node = try #require(properties[property] as? [String: Any], "\(schema).\(property)")
            }
            return try #require(node["enum"] as? [String], "\(schema) \(property ?? "")")
        }
        #expect(try values("DrillAnimation", "format") == [DrillMotion.format])
        #expect(try values("DrillAnimation", "surface") == DrillMotion.Surface.allCases.map(\.rawValue))
        #expect(try values("DrillEase") == DrillMotion.Ease.allCases.map(\.rawValue))
        #expect(try values("DrillFigure", "role") == DrillMotion.Role.allCases.map(\.rawValue))
        #expect(try values("DrillFigure", "racketHand") == DrillMotion.RacketHand.allCases.map(\.rawValue))
        #expect(try values("DrillBall", "kind") == DrillMotion.BallKind.allCases.map(\.rawValue))
        #expect(try values("DrillProp", "kind") == DrillMotion.PropKind.allCases.map(\.rawValue))
        #expect(try values("DrillProp", "side") == DrillMotion.PropSide.allCases.map(\.rawValue))
        // Equipment is an open set: a String in Swift, its known items the app's words.
        let equipment = try #require(schemas["DrillEquipment"] as? [String: Any])
        #expect(equipment["enum"] == nil)
        #expect(equipment["x-known-values"] as? [String] == Drills.knownEquipment)
    }

    // MARK: - The endpoint, as the local server answered it

    private func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: Canned(replies: replies))
    }

    @Test("GET /sports/FOOTBALL/drills in Bulgarian decodes, and its animations are the golden ones")
    func footballInBulgarian() async throws {
        let json = try Fixture.text("api-FOOTBALL-bg.json")
        let answer = try await client(["getSportDrills": (200, json)])
            .getSportDrills(path: .init(sport: "FOOTBALL"), query: .init(locale: .bg)).ok.body.json.data
        #expect(answer.sport == "FOOTBALL")
        #expect(answer.sports == ["TENNIS", "FOOTBALL"])
        let drill = try #require(answer.drills.first)
        #expect(drill.id == "fb-wall-pass")
        #expect(drill.title == "Пасове към стена")
        #expect(drill.level == .easy)
        #expect(drill.minutes == 8)
        #expect(drill.equipment == ["ball", "wall"])
        #expect(drill.partner == false)
        #expect(drill.steps.count == 4)
        #expect(drill.tips.count == 2)
        #expect(drill.safety?.isEmpty == false)
        try expectGolden(answer.drills, file: "FOOTBALL.samples.json")
    }

    @Test("GET /sports/TENNIS/drills in English decodes, and its animations are the golden ones")
    func tennisInEnglish() async throws {
        let json = try Fixture.text("api-TENNIS-en.json")
        let answer = try await client(["getSportDrills": (200, json)])
            .getSportDrills(path: .init(sport: "TENNIS"), query: .init(locale: .en)).ok.body.json.data
        #expect(answer.sport == "TENNIS")
        let drill = try #require(answer.drills.first)
        #expect(drill.id == "tn-wall-forehand")
        #expect(drill.title == "Forehand wall rally")
        #expect(drill.equipment == ["racket", "balls", "wall"])
        let animation = try DrillMotion.Animation(drill.animation)
        #expect(animation.figures.first?.racket == true)
        #expect(animation.cues?.map(\.step) == [0, 1, 2])
        try expectGolden(answer.drills, file: "TENNIS.samples.json")
    }

    @Test("no safety note is null, and an equipment item a newer server adds still decodes")
    func nullSafetyAndNewEquipment() async throws {
        let json = try Fixture.text("api-FOOTBALL-bg.json")
        let safety = try #require(json.range(of: #""safety":"[^"]*""#, options: .regularExpression).map { String(json[$0]) })
        let changed = json
            .replacingOccurrences(of: safety, with: #""safety":null"#)
            .replacingOccurrences(of: #""equipment":["ball","wall"]"#, with: #""equipment":["ball","skipping-rope","wall","ball"]"#)
        #expect(changed != json)
        let answer = try await client(["getSportDrills": (200, changed)])
            .getSportDrills(path: .init(sport: "FOOTBALL")).ok.body.json.data
        let drill = try #require(answer.drills.first)
        #expect(drill.safety == nil)
        #expect(drill.equipment == ["ball", "skipping-rope", "wall", "ball"])
        #expect(Drills.shownEquipment(drill.equipment) == ["ball", "wall"])
    }

    @Test("a sport without drills is an empty list; one the server does not know is 400")
    func emptyAndUnknown() async throws {
        let padel = #"{"data":{"sport":"PADEL","sports":["TENNIS","FOOTBALL"],"drills":[]}}"#
        let answer = try await client(["getSportDrills": (200, padel)])
            .getSportDrills(path: .init(sport: "PADEL")).ok.body.json.data
        #expect(answer.drills.isEmpty)
        #expect(answer.sports == ["TENNIS", "FOOTBALL"])
        let curling = #"{"error":{"code":"BAD_REQUEST","message":"Invalid sport: CURLING","requestId":"44f2909a-0bf9-4fea-a958-ee70957ecccc","details":{"field":"sport"}}}"#
        let refused = try await client(["getSportDrills": (400, curling)])
            .getSportDrills(path: .init(sport: "CURLING"))
        guard case .badRequest = refused else {
            Issue.record("expected 400, got \(refused)")
            return
        }
    }

    // MARK: - The chip's rules

    @Test("the sport «Тренировка» opens on")
    func defaultSport() {
        let withDrills = ["TENNIS", "FOOTBALL"]
        #expect(Drills.defaultSport(stats: "FOOTBALL", withDrills: withDrills) == "FOOTBALL")
        #expect(Drills.defaultSport(stats: "FOOTBALL5", withDrills: withDrills) == "FOOTBALL")
        #expect(Drills.defaultSport(stats: "PADEL", withDrills: withDrills) == "TENNIS")
        #expect(Drills.defaultSport(stats: nil, withDrills: withDrills) == "TENNIS")
        #expect(Drills.defaultSport(stats: "FOOTBALL5", withDrills: ["TENNIS"]) == "TENNIS")
        #expect(Drills.defaultSport(stats: "TENNIS", withDrills: []) == nil)
        #expect(Drills.firstAsk(picked: "TENNIS", stats: "FOOTBALL") == "TENNIS")
        #expect(Drills.firstAsk(picked: nil, stats: "FOOTBALL5") == "FOOTBALL")
        #expect(Drills.firstAsk(picked: nil, stats: nil) == Sports.known[0])
    }

    @Test("equipment: the known items, each once, in the drill's order")
    func equipment() {
        #expect(Drills.shownEquipment(["wall", "ball"]) == ["wall", "ball"])
        #expect(Drills.shownEquipment(["ball", "frisbee", "ball", "cones"]) == ["ball", "cones"])
        #expect(Drills.shownEquipment([]).isEmpty)
    }

    // MARK: - Helpers

    /// Each served drill's animation, converted, against the golden samples
    /// of the drill with its id.
    private func expectGolden(_ drills: [Components.Schemas.Drill], file: String) throws {
        let golden = try Self.drills(file)
        for drill in drills {
            let fixture = try #require(golden.first { $0.id == drill.id }, "\(drill.id) has golden samples")
            let animation = try DrillMotion.Animation(drill.animation)
            #expect(animation == fixture.animation, "\(drill.id): the API serves the fixture's animation")
            var numbers = 0
            for sample in fixture.samples {
                var found: [String] = []
                compare(try JSON(encoding: animation.frame(at: sample.at)), sample.frame, at: "\(drill.id)@\(sample.at)", into: &found, numbers: &numbers)
                #expect(found.isEmpty, "\(found.prefix(8).joined(separator: "\n"))")
            }
            #expect(numbers > 500)
        }
    }

    private static func drills(_ file: String) throws -> [SampleDrill] {
        try JSONDecoder().decode(SampleFile.self, from: Fixture.data(file)).drills
    }

    private static func contract() throws -> DrillMotion.Animation {
        try #require(try drills("contract.samples.json").first?.animation)
    }
}

// MARK: - The fixtures

private enum Fixture {
    static let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/drills")

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: folder.appending(path: name))
    }

    static func text(_ name: String) throws -> String {
        String(decoding: try data(name), as: UTF8.self)
    }

    /// The vendored spec's schemas, as the generator reads them.
    static func specSchemas() throws -> [String: Any] {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/PlayerzAPI/openapi.json")
        let spec = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let components = try #require(spec["components"] as? [String: Any])
        return try #require(components["schemas"] as? [String: Any])
    }
}

/// A `<SPORT>.samples.json`: per drill, its animation and `{ at, frame }`.
private struct SampleFile: Decodable {
    let format: String
    let drills: [SampleDrill]
}

private struct SampleDrill: Decodable {
    let id: String
    let animation: DrillMotion.Animation
    let samples: [Sample]
}

private struct Sample: Decodable {
    let at: Double
    let frame: JSON
}

/// The same file, its animations read by the generated client's types.
private struct GeneratedFile: Decodable {
    struct Drill: Decodable {
        let animation: Components.Schemas.DrillAnimation
    }
    let drills: [Drill]
}

/// Any JSON value, to compare a frame with a sample field by field.
private enum JSON: Decodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([String: JSON])

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let bool = try? value.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let string = try? value.decode(String.self) {
            self = .string(string)
        } else if let array = try? value.decode([JSON].self) {
            self = .array(array)
        } else {
            self = .object(try value.decode([String: JSON].self))
        }
    }

    /// An encodable value as the JSON it writes.
    init(encoding value: some Encodable) throws {
        self = try JSONDecoder().decode(JSON.self, from: JSONEncoder().encode(value))
    }
}

/// Where `got` differs from `want`: a number by more than the tolerance, a
/// boolean, a string, a key or a length at all.
private func compare(_ got: JSON, _ want: JSON, at path: String, into found: inout [String], numbers: inout Int) {
    switch (got, want) {
    case let (.number(a), .number(b)):
        numbers += 1
        if !(abs(a - b) <= DrillMotionTests.tolerance) { found.append("\(path): \(a), want \(b)") }
    case let (.array(a), .array(b)):
        guard a.count == b.count else {
            found.append("\(path): \(a.count) items, want \(b.count)")
            return
        }
        for (i, (x, y)) in zip(a, b).enumerated() {
            compare(x, y, at: "\(path)[\(i)]", into: &found, numbers: &numbers)
        }
    case let (.object(a), .object(b)):
        for key in Set(a.keys).union(b.keys).sorted() {
            switch (a[key], b[key]) {
            case let (x?, y?): compare(x, y, at: "\(path).\(key)", into: &found, numbers: &numbers)
            case (nil, _): found.append("\(path).\(key): missing")
            case (_, nil): found.append("\(path).\(key): not in the sample")
            }
        }
    default:
        if got != want { found.append("\(path): \(got), want \(want)") }
    }
}
