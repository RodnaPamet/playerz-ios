import Foundation

/// playerz-figure/1, the drills' looping animations in «Профил» →
/// «Тренировка» (playerz-ios#130, owner 2026-12-03): the Swift half of
/// projectZ `src/lib/drills/motion.ts`.
///
/// docs/drills.md in projectZ is the contract and motion.ts its executable
/// half. This is a port of the model, the rig, forward kinematics and the
/// sampler, held to the golden samples the server writes from motion.ts
/// (`Tests/PlayerzAPITests/Fixtures/drills`, copied from projectZ
/// `scripts/drills/fixtures`): every number within 1e-6, every other value
/// exactly. The validator stays on the server; what reaches the app has
/// passed it. Doubles throughout, as in JavaScript.
///
/// ═══ THE MODEL ═══
///
/// A loop of `duration` seconds. A figure is a list of keys: where the pelvis
/// is, which way the figure faces, and twelve ABSOLUTE bone angles in degrees
/// (thirteen with a racket). Between two keys every number is interpolated
/// linearly in the eased time fraction of the earlier key's `ease`; angles do
/// not wrap. A ball's `hidden` and a racket's `racketFront` are discrete and
/// belong to the segment that starts at their key. Props never move.
public enum DrillMotion {
    /// The format this port draws. A newer one fails the generated client's
    /// decoding before it reaches here (its `format` is a closed enum).
    public static let format = "playerz-figure/1"

    // MARK: - Values

    public enum Surface: String, Codable, Hashable, Sendable, CaseIterable {
        case grass, turf, clay, hard, indoor
    }

    /// The easing of the segment that starts at a key (`ease(_:_:)`).
    public enum Ease: String, Codable, Hashable, Sendable, CaseIterable {
        case linear
        case `in`
        case out
        case inOut
    }

    public enum Role: String, Codable, Hashable, Sendable, CaseIterable {
        case player, partner
    }

    public enum BallKind: String, Codable, Hashable, Sendable, CaseIterable {
        case football, tennis
    }

    /// The hand that holds a racket, as the camera sees the figure: `near`
    /// (the side facing the camera) or `far`.
    public enum RacketHand: String, Codable, Hashable, Sendable, CaseIterable {
        case near, far
    }

    public enum PropKind: String, Codable, Hashable, Sendable, CaseIterable {
        case cone, disc, wall, goal, net, line, target, ladder, hurdle, basket
    }

    /// Where a wall's body or a goal's net is, seen from its `x`.
    public enum PropSide: String, Codable, Hashable, Sendable, CaseIterable {
        case right, left
    }

    /// A point or a direction in the world, metres: x to the right, y up.
    /// In JSON `[x, y]`, as the fixtures write it.
    public struct Point: Hashable, Sendable, Codable {
        public var x: Double
        public var y: Double

        public init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }

        public init(from decoder: any Decoder) throws {
            var pair = try decoder.unkeyedContainer()
            x = try pair.decode(Double.self)
            y = try pair.decode(Double.self)
            guard pair.isAtEnd else {
                throw DecodingError.dataCorruptedError(in: pair, debugDescription: "a point is [x, y]")
            }
        }

        public func encode(to encoder: any Encoder) throws {
            var pair = encoder.unkeyedContainer()
            try pair.encode(x)
            try pair.encode(y)
        }
    }

    /// `view`: the frame's width in the world, `[xMin, xMax]`. The frame is
    /// 16:9, so its height is 9/16 of the width.
    public struct ViewRange: Hashable, Sendable, Codable {
        public var xMin: Double
        public var xMax: Double

        public var width: Double { xMax - xMin }

        public init(xMin: Double, xMax: Double) throws {
            guard xMin.isFinite, xMax.isFinite, xMax > xMin else {
                throw DrillMotion.Problem("\"view\" must be [xMin, xMax] with xMax > xMin")
            }
            self.xMin = xMin
            self.xMax = xMax
        }

        public init(from decoder: any Decoder) throws {
            var pair = try decoder.unkeyedContainer()
            let xMin = try pair.decode(Double.self)
            let xMax = try pair.decode(Double.self)
            guard pair.isAtEnd, xMax > xMin else {
                throw DecodingError.dataCorruptedError(in: pair, debugDescription: "\"view\" must be [xMin, xMax] with xMax > xMin")
            }
            self.xMin = xMin
            self.xMax = xMax
        }

        public func encode(to encoder: any Encoder) throws {
            var pair = encoder.unkeyedContainer()
            try pair.encode(xMin)
            try pair.encode(xMax)
        }
    }

    /// A figure at one instant: a key without its time, easing and racket
    /// layer. The sampler answers one per figure.
    public struct Pose: Hashable, Sendable, Codable {
        /// The pelvis in the world.
        public var x: Double
        public var y: Double
        /// +1 faces right, −1 left; between two keys a turn passes through 0.
        public var facing: Double
        /// Up-pointing bones: 0 is straight up, positive leans forward.
        public var torso: Double
        public var head: Double
        /// Down-pointing bones: 0 is straight down, positive swings forward.
        public var nearUpperArm: Double
        public var nearForearm: Double
        public var farUpperArm: Double
        public var farForearm: Double
        public var nearThigh: Double
        public var nearShin: Double
        public var nearFoot: Double
        public var farThigh: Double
        public var farShin: Double
        public var farFoot: Double
        /// The racket's direction from the grip; only on a figure that holds one.
        public var racket: Double?
    }

    /// A figure's key: its pose at `t`, and what the segment that starts here does.
    public struct Key: Hashable, Sendable {
        public var t: Double
        public var pose: Pose
        /// The racket's layer from this key to the next: true on top, false
        /// behind the torso; nil is the hand's default (`defaultRacketFront`).
        public var racketFront: Bool?
        /// The easing from this key to the next; nil is linear.
        public var ease: Ease?
    }

    public struct Figure: Hashable, Sendable, Codable {
        public var role: Role
        /// A racket in the hand `racketHand` names; every key then has a `racket` angle.
        public var racket: Bool
        public var racketHand: RacketHand?
        /// At least one, in time order (the server's validator holds them to
        /// 0 first, strictly increasing, the duration last).
        public private(set) var keys: [Key]

        public init(role: Role, racket: Bool, racketHand: RacketHand? = nil, keys: [Key]) throws {
            guard !keys.isEmpty else { throw DrillMotion.Problem("a figure has no keys") }
            self.role = role
            self.racket = racket
            self.racketHand = racketHand
            self.keys = keys
        }

        private enum CodingKeys: String, CodingKey { case role, racket, racketHand, keys }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            role = try c.decode(Role.self, forKey: .role)
            racket = try c.decode(Bool.self, forKey: .racket)
            racketHand = try c.decodeIfPresent(RacketHand.self, forKey: .racketHand)
            keys = try c.decode([Key].self, forKey: .keys)
            guard !keys.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .keys, in: c, debugDescription: "a figure has no keys")
            }
        }
    }

    public struct BallKey: Hashable, Sendable, Codable {
        public var t: Double
        /// The ball's centre; on the ground it is at y = its radius.
        public var x: Double
        public var y: Double
        /// Extra height at the middle of the segment that starts here: a flight.
        public var arc: Double?
        /// Hides the ball for the segment that starts here.
        public var hidden: Bool?
        public var ease: Ease?
    }

    public struct Ball: Hashable, Sendable, Codable {
        public var kind: BallKind
        /// At least one, in time order.
        public private(set) var keys: [BallKey]

        public init(kind: BallKind, keys: [BallKey]) throws {
            guard !keys.isEmpty else { throw DrillMotion.Problem("a ball has no keys") }
            self.kind = kind
            self.keys = keys
        }

        private enum CodingKeys: String, CodingKey { case kind, keys }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = try c.decode(BallKind.self, forKey: .kind)
            keys = try c.decode([BallKey].self, forKey: .keys)
            guard !keys.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .keys, in: c, debugDescription: "a ball has no keys")
            }
        }
    }

    /// A static prop on the ground line. `x2` is the other end of a `line`
    /// or a `ladder`; `side` is a wall's or a goal's (right when absent);
    /// `height` a wall's (2.4 when absent).
    public struct Prop: Hashable, Sendable, Codable {
        public var kind: PropKind
        public var x: Double
        public var x2: Double?
        public var side: PropSide?
        public var height: Double?
    }

    /// From `t` on, step `step` (0-based) of the drill's text is the one shown.
    public struct Cue: Hashable, Sendable, Codable {
        public var t: Double
        public var step: Int
    }

    public struct Animation: Hashable, Sendable, Codable {
        public var format: String
        /// One loop, seconds.
        public var duration: Double
        /// The frame that best shows the drill as a still; `posterTime`.
        public var poster: Double?
        public var view: ViewRange
        public var surface: Surface
        public var props: [Prop]
        public var figures: [Figure]
        public var balls: [Ball]
        public var cues: [Cue]?

        private enum CodingKeys: String, CodingKey {
            case format, duration, poster, view, surface, props, figures, balls, cues
        }

        init(
            duration: Double, poster: Double?, view: ViewRange, surface: Surface,
            props: [Prop], figures: [Figure], balls: [Ball], cues: [Cue]?
        ) throws {
            guard duration.isFinite, duration > 0 else {
                throw DrillMotion.Problem("\"duration\" must be a positive number of seconds")
            }
            format = DrillMotion.format
            self.duration = duration
            self.poster = poster
            self.view = view
            self.surface = surface
            self.props = props
            self.figures = figures
            self.balls = balls
            self.cues = cues
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            format = try c.decode(String.self, forKey: .format)
            guard format == DrillMotion.format else {
                throw DecodingError.dataCorruptedError(forKey: .format, in: c, debugDescription: "not \(DrillMotion.format): \(format)")
            }
            duration = try c.decode(Double.self, forKey: .duration)
            guard duration > 0 else {
                throw DecodingError.dataCorruptedError(forKey: .duration, in: c, debugDescription: "\"duration\" must be positive")
            }
            poster = try c.decodeIfPresent(Double.self, forKey: .poster)
            view = try c.decode(ViewRange.self, forKey: .view)
            surface = try c.decode(Surface.self, forKey: .surface)
            props = try c.decode([Prop].self, forKey: .props)
            figures = try c.decode([Figure].self, forKey: .figures)
            balls = try c.decode([Ball].self, forKey: .balls)
            cues = try c.decodeIfPresent([Cue].self, forKey: .cues)
        }

        /// The poster frame's time, seconds: its `poster`, or 0.4 · duration.
        public var posterTime: Double { DrillMotion.posterTime(self) }

        /// The scene at `t` seconds, folded into the loop.
        public func frame(at t: Double) -> Frame { DrillMotion.sample(self, at: t) }
    }

    /// Why a model could not be made: a value the sampler cannot use.
    public struct Problem: Error, Hashable, Sendable, CustomStringConvertible {
        public let description: String
        init(_ description: String) { self.description = description }
    }

    // MARK: - The rig (docs/drills.md, "The rig")

    /// Bone lengths in metres.
    public enum Rig {
        /// Pelvis → neck, along the torso.
        public static let neck = 0.52
        /// Pelvis → shoulder, along the torso. Both arms start here.
        public static let shoulder = 0.48
        /// Neck → head centre, along the head.
        public static let head = 0.17
        public static let headRadius = 0.11
        public static let upperArm = 0.29
        public static let forearm = 0.26
        /// Wrist → hand centre, along the forearm.
        public static let hand = 0.03
        public static let handRadius = 0.04
        public static let thigh = 0.44
        public static let shin = 0.43
        /// Ankle → toe, along the foot.
        public static let toe = 0.17
        /// Ankle → heel, against the foot.
        public static let heel = 0.05
        /// A flat foot's centre line above its sole.
        public static let sole = 0.04
    }

    /// The pelvis of a figure standing straight on flat feet: 0.44 + 0.43 + 0.04.
    public static let standingPelvisY = Rig.thigh + Rig.shin + Rig.sole

    /// The racket, along its direction d from the grip G (the centre of the
    /// hand that holds it).
    public enum Racket {
        /// butt = G − 0.07·d
        public static let butt = 0.07
        /// throat = G + 0.30·d
        public static let throat = 0.3
        /// head centre = G + 0.46·d
        public static let head = 0.46
        /// The head is an ellipse: semi-axis 0.16 along d, 0.12 across.
        public static let headAlong = 0.16
        public static let headAcross = 0.12
    }

    /// Stroke widths of the bones in metres (docs/drills.md, "Drawing").
    public enum Stroke {
        public static let torso = 0.16
        public static let upperArm = 0.085
        public static let forearm = 0.075
        public static let thigh = 0.125
        public static let shin = 0.1
        public static let foot = 0.08
    }

    /// Drawn radius, metres; a ball on the ground has its centre at y = its
    /// radius. The tennis ball is about twice life size, so it reads on a phone.
    public static func ballRadius(_ kind: BallKind) -> Double {
        switch kind {
        case .football: 0.11
        case .tennis: 0.065
        }
    }

    /// Every colour of the drawing, 0xRRGGBB (motion.ts `COLORS`). The stage
    /// is dark in both app themes. Pairs are gradients, top first.
    public enum Colors {
        public static let stage: UInt32 = 0x15141D
        public static let groundLine: UInt32 = 0xFFFFFF
        public static let groundLineOpacity = 0.42
        public static func surface(_ surface: Surface) -> (top: UInt32, bottom: UInt32) {
            switch surface {
            case .grass: (0x2C5338, 0x1A2E21)
            case .turf: (0x1E5A4A, 0x14322A)
            case .clay: (0x6E3B2A, 0x3B2119)
            case .hard: (0x2A4C78, 0x192B45)
            case .indoor: (0x5B4633, 0x33281E)
            }
        }
        /// Gold at the head to rose at the feet.
        public static let player: (top: UInt32, bottom: UInt32) = (0xE0A440, 0xD9667A)
        /// Lavender.
        public static let partner: (top: UInt32, bottom: UInt32) = (0xBCAAFF, 0x8E7CE0)
        public static let shadow: UInt32 = 0x000000
        public static let racketFrame: UInt32 = 0xF1EEF9
        public static let racketGrip: UInt32 = 0x3B3650
        public static let racketStringsOpacity = 0.16
        public static let football: UInt32 = 0xF4F3F8
        public static let footballPatch: UInt32 = 0x2A2734
        public static let tennis: UInt32 = 0xD9EE45
        public static let tennisSeam: UInt32 = 0xFAFAF0
        public static let cone: UInt32 = 0xF0893C
        public static let marker: UInt32 = 0xF2C94C
        public static let wall: UInt32 = 0x2B2937
        public static let wallFace: UInt32 = 0x5E5974
        public static let white: UInt32 = 0xF4F3F8
        public static let netBody: UInt32 = 0xB9B4CB
        public static let target: UInt32 = 0xE8586B
        public static let basket: UInt32 = 0x9C98AE
    }

    /// The racket's layer when a key names none: in front for a near-hand
    /// racket, behind the torso for a far-hand one.
    public static func defaultRacketFront(_ hand: RacketHand?) -> Bool {
        hand != .far
    }

    /// The poster's time when an animation names none, as a fraction of its duration.
    public static let posterDefault = 0.4

    /// The animation's poster frame, seconds: its `poster`, or 0.4 · duration
    /// (computed, not rounded).
    public static func posterTime(_ animation: Animation) -> Double {
        animation.poster ?? posterDefault * animation.duration
    }

    // MARK: - Forward kinematics

    /// Every joint of a figure in world metres.
    public struct Joints: Hashable, Sendable, Codable {
        public var pelvis: Point
        public var neck: Point
        public var shoulder: Point
        /// The head's centre.
        public var head: Point
        public var nearElbow: Point
        public var nearWrist: Point
        /// The hand's centre.
        public var nearHand: Point
        public var farElbow: Point
        public var farWrist: Point
        public var farHand: Point
        public var nearKnee: Point
        public var nearAnkle: Point
        public var nearToe: Point
        public var nearHeel: Point
        public var farKnee: Point
        public var farAnkle: Point
        public var farToe: Point
        public var farHeel: Point
        /// Only when the figure holds a racket.
        public var racket: RacketJoints?
    }

    public struct RacketJoints: Hashable, Sendable, Codable {
        public var butt: Point
        /// The centre of the hand that holds it (the figure's `racketHand`).
        public var grip: Point
        public var throat: Point
        /// The head's centre.
        public var head: Point
        /// The racket's direction d in the world: (facing · sin θ, −cos θ).
        public var axis: Point
    }

    private static let rad = Double.pi / 180

    /// The direction of an up-pointing bone (torso, head): (sin θ, cos θ).
    public static func up(_ degrees: Double) -> Point {
        Point(sin(degrees * rad), cos(degrees * rad))
    }

    /// The direction of a down-pointing bone (limbs, racket): (sin θ, −cos θ).
    public static func down(_ degrees: Double) -> Point {
        Point(sin(degrees * rad), -cos(degrees * rad))
    }

    private static func along(_ from: Point, _ length: Double, _ direction: Point) -> Point {
        Point(from.x + length * direction.x, from.y + length * direction.y)
    }

    /// Every joint of `pose` in world metres, with exactly the formulas of
    /// docs/drills.md: in the figure's own frame from the pelvis, then
    /// X = x + facing · x_local, Y = y + y_local. The racket's points come
    /// with a `racket` angle, from the centre of the `racketHand` hand.
    public static func forwardKinematics(_ pose: Pose, racketHand: RacketHand = .near) -> Joints {
        let pelvis = Point(0, 0)
        let torso = up(pose.torso)
        let neck = along(pelvis, Rig.neck, torso)
        let shoulder = along(pelvis, Rig.shoulder, torso)
        let head = along(neck, Rig.head, up(pose.head))

        func arm(_ upperArm: Double, _ forearm: Double) -> (elbow: Point, wrist: Point, hand: Point) {
            let elbow = along(shoulder, Rig.upperArm, down(upperArm))
            let fore = down(forearm)
            let wrist = along(elbow, Rig.forearm, fore)
            return (elbow, wrist, along(wrist, Rig.hand, fore))
        }
        func leg(_ thigh: Double, _ shin: Double, _ foot: Double) -> (knee: Point, ankle: Point, toe: Point, heel: Point) {
            let knee = along(pelvis, Rig.thigh, down(thigh))
            let ankle = along(knee, Rig.shin, down(shin))
            let direction = down(foot)
            return (knee, ankle, along(ankle, Rig.toe, direction), along(ankle, -Rig.heel, direction))
        }
        let near = arm(pose.nearUpperArm, pose.nearForearm)
        let far = arm(pose.farUpperArm, pose.farForearm)
        let nearLeg = leg(pose.nearThigh, pose.nearShin, pose.nearFoot)
        let farLeg = leg(pose.farThigh, pose.farShin, pose.farFoot)

        func world(_ p: Point) -> Point { Point(pose.x + pose.facing * p.x, pose.y + p.y) }
        var joints = Joints(
            pelvis: world(pelvis),
            neck: world(neck),
            shoulder: world(shoulder),
            head: world(head),
            nearElbow: world(near.elbow),
            nearWrist: world(near.wrist),
            nearHand: world(near.hand),
            farElbow: world(far.elbow),
            farWrist: world(far.wrist),
            farHand: world(far.hand),
            nearKnee: world(nearLeg.knee),
            nearAnkle: world(nearLeg.ankle),
            nearToe: world(nearLeg.toe),
            nearHeel: world(nearLeg.heel),
            farKnee: world(farLeg.knee),
            farAnkle: world(farLeg.ankle),
            farToe: world(farLeg.toe),
            farHeel: world(farLeg.heel)
        )
        if let angle = pose.racket {
            let d = down(angle)
            let grip = racketHand == .far ? far.hand : near.hand
            joints.racket = RacketJoints(
                butt: world(along(grip, -Racket.butt, d)),
                grip: world(grip),
                throat: world(along(grip, Racket.throat, d)),
                head: world(along(grip, Racket.head, d)),
                axis: Point(pose.facing * d.x, d.y)
            )
        }
        return joints
    }

    // MARK: - Sampling

    /// The eased fraction of a segment: `in` = s², `out` = 1 − (1 − s)²,
    /// `inOut` = s²(3 − 2s); linear when nil.
    public static func ease(_ kind: Ease?, _ s: Double) -> Double {
        switch kind ?? .linear {
        case .in: s * s
        case .out: 1 - (1 - s) * (1 - s)
        case .inOut: s * s * (3 - 2 * s)
        case .linear: s
        }
    }

    /// `t` folded into one loop, [0, duration): the remainder of t / duration
    /// with the sign of t, plus the duration when it is negative. A tiny
    /// negative t can round up to the duration itself, the loop's start
    /// again, so that is 0; so is a t that is not a finite number.
    public static func loopTime(duration: Double, _ t: Double) -> Double {
        guard t.isFinite, duration > 0 else { return 0 }
        let r = t.truncatingRemainder(dividingBy: duration)
        let folded = r < 0 ? r + duration : r
        // `+ 0` turns −0 into 0.
        return folded >= duration ? 0 : folded + 0
    }

    private static func lerp(_ a: Double, _ b: Double, _ s: Double) -> Double {
        a + (b - a) * s
    }

    /// The segment of `keys` that `t` falls in and the eased fraction
    /// through it: a segment runs from its own key's time up to the next
    /// key's (at a key's time, the segment that STARTS there), and the last
    /// one also includes its end. `keys` is never empty (the inits refuse it).
    private static func segment<K: TimedKey>(_ keys: [K], _ t: Double) -> (a: K, b: K, s: Double) {
        var i = 0
        while i < keys.count - 2 && keys[i + 1].t <= t { i += 1 }
        let a = keys[i]
        let b = i + 1 < keys.count ? keys[i + 1] : a
        let span = b.t - a.t
        let u = span > 0 ? min(1, max(0, (t - a.t) / span)) : 0
        return (a, b, ease(a.ease, u))
    }

    /// Whether a figure's racket is drawn in front at `t` (seconds into the
    /// loop): the `racketFront` of the key that starts the segment `t` is in,
    /// or the hand's default. Never interpolated.
    public static func racketFront(_ figure: Figure, at t: Double) -> Bool {
        segment(figure.keys, t).a.racketFront ?? defaultRacketFront(figure.racketHand)
    }

    /// A figure's interpolated pose at `t` (seconds into the loop).
    public static func pose(_ figure: Figure, at t: Double) -> Pose {
        let (a, b, s) = segment(figure.keys, t)
        let p = a.pose, q = b.pose
        return Pose(
            x: lerp(p.x, q.x, s),
            y: lerp(p.y, q.y, s),
            facing: lerp(p.facing, q.facing, s),
            torso: lerp(p.torso, q.torso, s),
            head: lerp(p.head, q.head, s),
            nearUpperArm: lerp(p.nearUpperArm, q.nearUpperArm, s),
            nearForearm: lerp(p.nearForearm, q.nearForearm, s),
            farUpperArm: lerp(p.farUpperArm, q.farUpperArm, s),
            farForearm: lerp(p.farForearm, q.farForearm, s),
            nearThigh: lerp(p.nearThigh, q.nearThigh, s),
            nearShin: lerp(p.nearShin, q.nearShin, s),
            nearFoot: lerp(p.nearFoot, q.nearFoot, s),
            farThigh: lerp(p.farThigh, q.farThigh, s),
            farShin: lerp(p.farShin, q.farShin, s),
            farFoot: lerp(p.farFoot, q.farFoot, s),
            racket: figure.racket ? lerp(p.racket ?? 0, q.racket ?? 0, s) : nil
        )
    }

    /// A figure at one instant, as the drawing needs it.
    public struct FigureFrame: Hashable, Sendable, Codable {
        public var role: Role
        public var facing: Double
        /// Only for a figure that holds a racket: true when the racket is
        /// drawn on top (after the near arm), false behind the torso.
        public var racketFront: Bool?
        /// The interpolated key.
        public var key: Pose
        public var joints: Joints
    }

    public struct BallFrame: Hashable, Sendable, Codable {
        public var kind: BallKind
        public var x: Double
        public var y: Double
        public var visible: Bool
        /// Radians, for the drawing only: −x / radius, so a ball rolling right
        /// turns clockwise.
        public var rot: Double
    }

    public struct Frame: Hashable, Sendable, Codable {
        /// Seconds into the loop: the asked time folded into [0, duration).
        public var t: Double
        public var figures: [FigureFrame]
        public var balls: [BallFrame]
    }

    /// A ball at `t` (seconds into the loop).
    public static func ball(_ ball: Ball, at t: Double) -> BallFrame {
        let (a, b, s) = segment(ball.keys, t)
        let x = lerp(a.x, b.x, s)
        let y = lerp(a.y, b.y, s) + 4 * (a.arc ?? 0) * s * (1 - s)
        return BallFrame(kind: ball.kind, x: x, y: y, visible: a.hidden != true, rot: -x / ballRadius(ball.kind))
    }

    /// The whole scene at time `t`, which wraps modulo the duration: every
    /// figure (its role, facing, racket layer, interpolated key and joints)
    /// and every ball. motion.ts `sampleAnimation`, which the golden samples
    /// are written from.
    public static func sample(_ animation: Animation, at t: Double) -> Frame {
        let at = loopTime(duration: animation.duration, t)
        return Frame(
            t: at,
            figures: animation.figures.map { figure in
                let key = pose(figure, at: at)
                let hand: RacketHand = figure.racketHand == .far ? .far : .near
                return FigureFrame(
                    role: figure.role,
                    facing: key.facing,
                    racketFront: figure.racket ? racketFront(figure, at: at) : nil,
                    key: key,
                    joints: forwardKinematics(key, racketHand: hand)
                )
            },
            balls: animation.balls.map { ball($0, at: at) }
        )
    }

    // MARK: - Cues

    /// The step of the drill's text the animation shows at `t` (folded into
    /// the loop): the last cue at or before it. Nil without cues, or before
    /// the first.
    public static func step(_ animation: Animation, at t: Double) -> Int? {
        let at = loopTime(duration: animation.duration, t)
        return (animation.cues ?? []).last { $0.t <= at }?.step
    }

    /// Loop seconds from `t` until the shown step can next change: to the
    /// next cue after it, or round the loop to the first. Nil without cues.
    public static func untilNextCue(_ animation: Animation, after t: Double) -> Double? {
        guard let cues = animation.cues, let first = cues.first else { return nil }
        let at = loopTime(duration: animation.duration, t)
        if let next = cues.first(where: { $0.t > at }) { return next.t - at }
        return animation.duration - at + first.t
    }

    // MARK: - Playback

    /// Where a drawing is in its loop, kept like a stopwatch: an anchor time
    /// and the loop time it showed then, running at `speed` while playing.
    /// Pausing keeps the frame; playing again goes on from it; a new speed
    /// changes the pace from now, not the frame on show. The time grows
    /// without end; `sample` folds it into the loop.
    public struct Clock: Hashable, Sendable {
        public private(set) var anchor: Date
        public private(set) var anchorTime: Double
        public private(set) var speed: Double
        public private(set) var playing: Bool

        public init(at time: Double, playing: Bool, speed: Double = 1, now: Date = .now) {
            anchor = now
            anchorTime = time
            self.speed = speed
            self.playing = playing
        }

        /// The loop time on show at `date`.
        public func time(at date: Date) -> Double {
            playing ? anchorTime + date.timeIntervalSince(anchor) * speed : anchorTime
        }

        public mutating func play(at now: Date = .now) {
            guard !playing else { return }
            anchor = now
            playing = true
        }

        public mutating func pause(at now: Date = .now) {
            guard playing else { return }
            anchorTime = time(at: now)
            anchor = now
            playing = false
        }

        public mutating func setSpeed(_ speed: Double, at now: Date = .now) {
            anchorTime = time(at: now)
            anchor = now
            self.speed = speed
        }
    }
}

/// A key the sampler can find a segment in: its time and its easing.
private protocol TimedKey {
    var t: Double { get }
    var ease: DrillMotion.Ease? { get }
}

extension DrillMotion.Key: TimedKey {}
extension DrillMotion.BallKey: TimedKey {}

// MARK: - A figure key's JSON: flat, the pose's fields beside t, racketFront and ease

extension DrillMotion.Key: Codable {
    private enum CodingKeys: String, CodingKey { case t, racketFront, ease }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        t = try c.decode(Double.self, forKey: .t)
        racketFront = try c.decodeIfPresent(Bool.self, forKey: .racketFront)
        ease = try c.decodeIfPresent(DrillMotion.Ease.self, forKey: .ease)
        pose = try DrillMotion.Pose(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try pose.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(t, forKey: .t)
        try c.encodeIfPresent(racketFront, forKey: .racketFront)
        try c.encodeIfPresent(ease, forKey: .ease)
    }
}

// MARK: - From the generated client

extension DrillMotion.Animation {
    /// The generated client's animation as the sampler's model, field by
    /// field. Throws only on what the model refuses (a figure or a ball
    /// without keys, a view or duration it cannot draw): every enum here is
    /// the spec's, value for value (DrillMotionTests holds them to it).
    public init(_ api: Components.Schemas.DrillAnimation) throws {
        guard api.view.count == 2 else { throw DrillMotion.Problem("\"view\" must be [xMin, xMax]") }
        try self.init(
            duration: api.duration,
            poster: api.poster,
            view: DrillMotion.ViewRange(xMin: api.view[0], xMax: api.view[1]),
            surface: try known(api.surface.rawValue),
            props: try api.props.map { prop in
                DrillMotion.Prop(
                    kind: try known(prop.kind.rawValue),
                    x: prop.x,
                    x2: prop.x2,
                    side: try prop.side.map { try known($0.rawValue) },
                    height: prop.height
                )
            },
            figures: try api.figures.map { figure in
                try DrillMotion.Figure(
                    role: try known(figure.role.rawValue),
                    racket: figure.racket,
                    racketHand: try figure.racketHand.map { try known($0.rawValue) },
                    keys: try figure.keys.map { key in
                        DrillMotion.Key(
                            t: key.t,
                            pose: DrillMotion.Pose(
                                x: key.x, y: key.y, facing: key.facing,
                                torso: key.torso, head: key.head,
                                nearUpperArm: key.nearUpperArm, nearForearm: key.nearForearm,
                                farUpperArm: key.farUpperArm, farForearm: key.farForearm,
                                nearThigh: key.nearThigh, nearShin: key.nearShin, nearFoot: key.nearFoot,
                                farThigh: key.farThigh, farShin: key.farShin, farFoot: key.farFoot,
                                racket: key.racket
                            ),
                            racketFront: key.racketFront,
                            ease: try key.ease.map { try known($0.rawValue) }
                        )
                    }
                )
            },
            balls: try api.balls.map { ball in
                try DrillMotion.Ball(
                    kind: try known(ball.kind.rawValue),
                    keys: try ball.keys.map { key in
                        DrillMotion.BallKey(
                            t: key.t, x: key.x, y: key.y, arc: key.arc, hidden: key.hidden,
                            ease: try key.ease.map { try known($0.rawValue) }
                        )
                    }
                )
            },
            cues: api.cues?.map { DrillMotion.Cue(t: $0.t, step: $0.step) }
        )
    }
}

/// One of the model's values from the spec's raw string.
private func known<Value: RawRepresentable>(_ raw: String) throws -> Value where Value.RawValue == String {
    guard let value = Value(rawValue: raw) else {
        throw DrillMotion.Problem("\(Value.self) does not know \(raw)")
    }
    return value
}
