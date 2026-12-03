import PlayerzAPI
import SwiftUI

/// One frame of a drill, drawn into a Canvas exactly as projectZ
/// `src/lib/drills/svg.ts` `frameSvg` draws it (docs/drills.md, "Drawing"):
/// the same shapes, sizes, colours and layers, in the same order. Change
/// the look there first; this follows it.
///
/// ═══ THE STAGE ═══
///
/// World x maps onto the width: s = width / (xMax − xMin) points a metre,
/// px = (x − xMin) · s. The ground line is at 80 % of the height and y goes
/// up from it: py = 0.8 · height − y · s. Every length is in metres and
/// scales with s; only the ground line keeps at least one pixel.
///
/// Painting order: the stage, the ground band and line, the props, every
/// shadow, the figures in order (far arm and leg as one layer at 50 %, the
/// racket when it is behind, torso, head, near leg, the near arm's outline,
/// the near arm, the racket when it is in front), the balls last, a tennis
/// ball on its halo.
struct DrillDrawing {
    let animation: DrillMotion.Animation
    let frame: DrillMotion.Frame
    let size: CGSize
    /// Pixels a point: the ground line is never thinner than one pixel.
    let displayScale: CGFloat

    /// svg.ts `GROUND_AT`: the ground line's place from the top, a fraction of the height.
    static let groundAt = 0.8

    /// svg.ts `DRAWING`: the drawing's shapes, metres unless said otherwise.
    enum Shape {
        static let groundLine = 0.025
        /// Every shadow's fill: black at these opacities at the centre, halfway and the rim.
        static let shadowStops = [0.7, 0.42, 0]
        static let figureShadowPad = 0.16
        static let figureShadowRy = 0.06
        static let figureShadowFade = 1.2
        static let figureShadowMin = 0.35
        static let ballShadowRx = 1.2
        static let ballShadowGrow = 0.25
        static let ballShadowRy = 0.38
        static let ballShadowFade = 2.5
        static let ballShadowMin = 0.2
        /// The near arm's outline in the stage colour, each side.
        static let armOutline = 0.022
        static let racketShaft = 0.032
        static let racketGrip = 0.044
        static let racketGripLength = 0.17
        static let racketRim = 0.026
        /// The racket behind the torso is one layer at this opacity.
        static let racketBehind = 0.6
        /// A tennis ball's halo: this many radii, the ball's colour from
        /// `haloOpacity` at the centre to 0 at the rim.
        static let haloRadius = 2.2
        static let haloOpacity = 0.25
        static let wallDepth = 3.0
        static let wallFace = 0.035
        static let wallCourse = 0.3
        /// The far limbs' layer.
        static let farLayer = 0.5
    }

    /// A quarter circle as one cubic Bézier.
    static let kappa = 0.5522847498

    // MARK: - The frame's mapping

    private var s: Double { size.width / animation.view.width }
    private var groundY: Double { size.height * Self.groundAt }
    private func X(_ x: Double) -> Double { (x - animation.view.xMin) * s }
    private func Y(_ y: Double) -> Double { groundY - y * s }
    private func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: X(x), y: Y(y)) }
    private func pt(_ p: DrillMotion.Point) -> CGPoint { pt(p.x, p.y) }

    func draw(in gc: inout GraphicsContext) {
        stage(&gc)
        for prop in animation.props { self.prop(prop, &gc) }
        shadows(&gc)
        for figure in frame.figures { self.figure(figure, &gc) }
        balls(&gc)
    }

    // MARK: - Stage

    private func stage(_ gc: inout GraphicsContext) {
        gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.of(DrillMotion.Colors.stage)))
        let surface = DrillMotion.Colors.surface(animation.surface)
        gc.fill(
            Path(CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)),
            with: .linearGradient(
                Gradient(colors: [Ink.of(surface.top), Ink.of(surface.bottom)]),
                startPoint: CGPoint(x: 0, y: groundY),
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
        line(
            &gc, CGPoint(x: 0, y: groundY), CGPoint(x: size.width, y: groundY),
            Ink.of(DrillMotion.Colors.groundLine, DrillMotion.Colors.groundLineOpacity),
            width: max(1 / displayScale, Shape.groundLine * s), cap: .butt
        )
    }

    // MARK: - Props

    private func prop(_ prop: DrillMotion.Prop, _ gc: inout GraphicsContext) {
        let x = prop.x
        let white = Ink.of(DrillMotion.Colors.white)
        let marker = Ink.of(DrillMotion.Colors.marker)
        switch prop.kind {
        case .cone:
            // 0.23 tall, a light band at half height, on a square base.
            let cone = Ink.of(DrillMotion.Colors.cone)
            gc.fill(polygon([pt(x - 0.1, 0), pt(x - 0.03, 0.23), pt(x + 0.03, 0.23), pt(x + 0.1, 0)]), with: .color(cone))
            gc.fill(
                polygon([pt(x - 0.066, 0.11), pt(x - 0.053, 0.15), pt(x + 0.053, 0.15), pt(x + 0.066, 0.11)]),
                with: .color(white.opacity(0.75))
            )
            line(&gc, pt(x - 0.14, 0.01), pt(x + 0.14, 0.01), cone, width: 0.02 * s)
        case .disc:
            // A flat dome marker, 0.2 across and 0.05 high.
            var dome = Path()
            dome.move(to: pt(x - 0.1, 0))
            dome.addQuadCurve(to: pt(x + 0.1, 0), control: pt(x, 0.1))
            dome.closeSubpath()
            gc.fill(dome, with: .color(marker))
        case .wall:
            // The face at x, the body behind it on `side`, courses every 0.3.
            let h = prop.height ?? 2.4
            let back = x + (prop.side == .left ? -1 : 1) * Shape.wallDepth
            let face = Ink.of(DrillMotion.Colors.wallFace)
            gc.fill(polygon([pt(x, 0), pt(x, h), pt(back, h), pt(back, 0)]), with: .color(Ink.of(DrillMotion.Colors.wall)))
            var y = Shape.wallCourse
            while y < h - 0.05 {
                line(&gc, pt(x, y), pt(back, y), white.opacity(0.07), width: 0.014 * s)
                y += Shape.wallCourse
            }
            line(&gc, pt(x, h), pt(back, h), face, width: Shape.wallFace * s)
            line(&gc, pt(x, 0), pt(x, h), face, width: Shape.wallFace * s)
        case .goal:
            // The near post, 2.44 high; the net slopes 1.6 back to the ground.
            let dir: Double = prop.side == .left ? -1 : 1
            let back = x + dir * 1.6
            gc.fill(polygon([pt(x, 0), pt(x, 2.44), pt(back, 0)]), with: .color(white.opacity(0.06)))
            for k in 1..<8 {
                let mx = x + (dir * 1.6 * Double(k)) / 8
                line(&gc, pt(mx, 0), pt(mx, 2.44 * (1 - Double(k) / 8)), white.opacity(0.18), width: 0.012 * s)
            }
            line(&gc, pt(x, 2.44), pt(back, 0), white.opacity(0.4), width: 0.02 * s)
            line(&gc, pt(x, 0), pt(x, 2.44), white, width: 0.1 * s)
            disc(&gc, pt(x, 2.44), 0.07 * s, .color(white))
        case .net:
            // Seen along the court: a post 0.914 high with the white tape on top.
            line(&gc, pt(x, 0), pt(x, 0.88), Ink.of(DrillMotion.Colors.netBody), width: 0.04 * s)
            line(&gc, pt(x, 0.86), pt(x, 0.914), white, width: 0.06 * s)
        case .line:
            // A court line, a bright strip just under the ground line.
            let other = prop.x2 ?? x
            let lo = min(x, other), hi = max(x, other)
            gc.fill(Path(CGRect(x: X(lo), y: Y(0), width: (hi - lo) * s, height: 0.05 * s)), with: .color(white.opacity(0.8)))
        case .target:
            // A ring on the ground, seen almost edge-on.
            let centre = pt(x, 0.01)
            let rx = 0.35 * s, ry = 0.06 * s
            let ring = Path(ellipseIn: CGRect(x: centre.x - rx, y: centre.y - ry, width: 2 * rx, height: 2 * ry))
            let target = Ink.of(DrillMotion.Colors.target)
            gc.fill(ring, with: .color(target.opacity(0.22)))
            gc.stroke(ring, with: .color(target), lineWidth: 0.035 * s)
        case .ladder:
            // Rails along the ground, a rung every 0.45.
            let other = prop.x2 ?? x
            let lo = min(x, other), hi = max(x, other)
            line(&gc, pt(lo, 0.012), pt(hi, 0.012), marker.opacity(0.7), width: 0.018 * s)
            var rx = lo
            while rx <= hi + 1e-9 {
                gc.fill(Path(CGRect(x: X(rx - 0.02), y: Y(0.03), width: 0.04 * s, height: 0.03 * s)), with: .color(marker))
                rx += 0.45
            }
        case .hurdle:
            // A mini hurdle from the side: one upright 0.2 high on a foot, the bar end-on.
            line(&gc, pt(x - 0.09, 0.012), pt(x + 0.09, 0.012), marker, width: 0.024 * s)
            line(&gc, pt(x, 0), pt(x, 0.2), marker, width: 0.03 * s)
            disc(&gc, pt(x, 0.2), 0.03 * s, .color(marker))
        case .basket:
            // A wire basket on two legs, tennis balls on top.
            let wire = Ink.of(DrillMotion.Colors.basket)
            line(&gc, pt(x - 0.17, 0), pt(x - 0.13, 0.42), wire, width: 0.025 * s)
            line(&gc, pt(x + 0.17, 0), pt(x + 0.13, 0.42), wire, width: 0.025 * s)
            let tennis = Ink.of(DrillMotion.Colors.tennis)
            for (bx, by) in [(-0.12, 0.8), (-0.04, 0.81), (0.04, 0.8), (0.12, 0.81), (-0.08, 0.87), (0.08, 0.87)] {
                disc(&gc, pt(x + bx, by), 0.05 * s, .color(tennis))
            }
            let box = Path(CGRect(x: X(x - 0.19), y: Y(0.8), width: 0.38 * s, height: 0.38 * s))
            gc.fill(box, with: .color(white.opacity(0.08)))
            gc.stroke(box, with: .color(wire), lineWidth: 0.025 * s)
        }
    }

    // MARK: - Shadows

    /// A soft shadow under each figure, then under each visible ball: an
    /// ellipse on the ground line, a radial gradient of black.
    private func shadows(_ gc: inout GraphicsContext) {
        for figure in frame.figures {
            let j = figure.joints
            let feet = [j.nearAnkle, j.nearToe, j.nearHeel, j.farAnkle, j.farToe, j.farHeel]
            let lo = feet.map(\.x).min() ?? 0, hi = feet.map(\.x).max() ?? 0
            let lift = max(0, (feet.map(\.y).min() ?? 0) - DrillMotion.Rig.sole)
            let fade = clamp(1 - lift / Shape.figureShadowFade, Shape.figureShadowMin, 1)
            shadow(
                gc, centre: CGPoint(x: X((lo + hi) / 2), y: groundY),
                rx: ((hi - lo) / 2 + Shape.figureShadowPad) * s, ry: Shape.figureShadowRy * s, opacity: fade
            )
        }
        for ball in frame.balls where ball.visible {
            let r = DrillMotion.ballRadius(ball.kind)
            let lift = max(0, ball.y - r)
            let fade = clamp(1 - lift / Shape.ballShadowFade, Shape.ballShadowMin, 1)
            shadow(
                gc, centre: CGPoint(x: X(ball.x), y: groundY),
                rx: r * (Shape.ballShadowRx + Shape.ballShadowGrow * lift) * s, ry: r * Shape.ballShadowRy * s, opacity: fade
            )
        }
    }

    private static var shade: Gradient {
        Gradient(stops: [
            .init(color: Ink.of(DrillMotion.Colors.shadow, Shape.shadowStops[0]), location: 0),
            .init(color: Ink.of(DrillMotion.Colors.shadow, Shape.shadowStops[1]), location: 0.5),
            .init(color: Ink.of(DrillMotion.Colors.shadow, Shape.shadowStops[2]), location: 1),
        ])
    }

    /// An ellipse filled with a radial gradient stretched to it, as SVG's
    /// default (bounding-box) radial gradient fills an ellipse.
    private func shadow(_ gc: GraphicsContext, centre: CGPoint, rx: Double, ry: Double, opacity: Double) {
        guard rx > 0, ry > 0 else { return }
        var unit = gc
        unit.opacity = opacity
        unit.translateBy(x: centre.x, y: centre.y)
        unit.scaleBy(x: rx, y: ry)
        unit.fill(
            Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
            with: .radialGradient(Self.shade, center: .zero, startRadius: 0, endRadius: 1)
        )
    }

    // MARK: - Figures

    /// A figure: far arm and far leg as one layer at 50 % (their own overlaps
    /// do not darken), the racket here when it is behind, then torso, head,
    /// near leg, the near arm's outline in the stage colour, the near arm,
    /// and the racket here when it is in front. Bones are round-capped lines,
    /// the head and hands discs, all in one vertical gradient from the top of
    /// the head to the lowest sole, so it follows a crouch.
    private func figure(_ figure: DrillMotion.FigureFrame, _ gc: inout GraphicsContext) {
        let j = figure.joints
        let rig = DrillMotion.Rig.self
        let width = DrillMotion.Stroke.self
        let crown = j.head.y + rig.headRadius
        let sole = min(j.nearAnkle.y, j.nearToe.y, j.nearHeel.y, j.farAnkle.y, j.farToe.y, j.farHeel.y) - rig.sole
        let colours = figure.role == .partner ? DrillMotion.Colors.partner : DrillMotion.Colors.player
        let paint = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Ink.of(colours.top), Ink.of(colours.bottom)]),
            startPoint: CGPoint(x: 0, y: Y(crown)),
            endPoint: CGPoint(x: 0, y: Y(sole))
        )
        let stageInk = GraphicsContext.Shading.color(Ink.of(DrillMotion.Colors.stage))

        var far = gc
        far.opacity = Shape.farLayer
        far.drawLayer { layer in
            bone(&layer, j.shoulder, j.farElbow, width.upperArm, paint)
            bone(&layer, j.farElbow, j.farWrist, width.forearm, paint)
            disc(&layer, pt(j.farHand), rig.handRadius * s, paint)
            bone(&layer, j.pelvis, j.farKnee, width.thigh, paint)
            bone(&layer, j.farKnee, j.farAnkle, width.shin, paint)
            bone(&layer, j.farHeel, j.farToe, width.foot, paint)
        }

        let held = j.racket != nil && figure.key.racket != nil
        // A frame without the layer (a figure without a racket) draws none anyway.
        let front = figure.racketFront != false
        if held && !front { racket(figure, &gc, opacity: Shape.racketBehind) }

        bone(&gc, j.pelvis, j.neck, width.torso, paint)
        disc(&gc, pt(j.head), rig.headRadius * s, paint)
        bone(&gc, j.pelvis, j.nearKnee, width.thigh, paint)
        bone(&gc, j.nearKnee, j.nearAnkle, width.shin, paint)
        bone(&gc, j.nearHeel, j.nearToe, width.foot, paint)

        let o = Shape.armOutline
        bone(&gc, j.shoulder, j.nearElbow, width.upperArm + 2 * o, stageInk)
        bone(&gc, j.nearElbow, j.nearWrist, width.forearm + 2 * o, stageInk)
        disc(&gc, pt(j.nearHand), (rig.handRadius + o) * s, stageInk)

        bone(&gc, j.shoulder, j.nearElbow, width.upperArm, paint)
        bone(&gc, j.nearElbow, j.nearWrist, width.forearm, paint)
        disc(&gc, pt(j.nearHand), rig.handRadius * s, paint)

        if held && front { racket(figure, &gc, opacity: 1) }
    }

    /// The racket: a light shaft butt → throat, a dark grip from the butt,
    /// and the head, an ellipse 0.16 along the axis and 0.12 across, rimmed,
    /// its strings a light wash. Mid-turn the facing squeezes the head like
    /// every other point, so it is the unit circle mapped by
    /// centre + u · 0.16·axis + v · 0.12·across, four cubic Béziers. One
    /// layer at `opacity`: 1 in front, 0.6 behind the torso.
    private func racket(_ figure: DrillMotion.FigureFrame, _ gc: inout GraphicsContext, opacity: Double) {
        guard let r = figure.joints.racket, let angle = figure.key.racket else { return }
        let theta = angle * Double.pi / 180
        let across = (x: figure.facing * cos(theta), y: sin(theta))
        let along = DrillMotion.Racket.headAlong, wide = DrillMotion.Racket.headAcross
        func map(_ u: Double, _ v: Double) -> CGPoint {
            pt(
                r.head.x + u * along * r.axis.x + v * wide * across.x,
                r.head.y + u * along * r.axis.y + v * wide * across.y
            )
        }
        let k = Self.kappa
        var head = Path()
        head.move(to: map(1, 0))
        head.addCurve(to: map(0, 1), control1: map(1, k), control2: map(k, 1))
        head.addCurve(to: map(-1, 0), control1: map(-k, 1), control2: map(-1, k))
        head.addCurve(to: map(0, -1), control1: map(-1, -k), control2: map(-k, -1))
        head.addCurve(to: map(1, 0), control1: map(k, -1), control2: map(1, -k))
        head.closeSubpath()
        let gripEnd = DrillMotion.Point(
            r.butt.x + Shape.racketGripLength * r.axis.x,
            r.butt.y + Shape.racketGripLength * r.axis.y
        )
        let frameInk = Ink.of(DrillMotion.Colors.racketFrame)
        let drawRacket = { (layer: inout GraphicsContext) in
            line(&layer, pt(r.butt), pt(r.throat), frameInk, width: Shape.racketShaft * s)
            line(&layer, pt(r.butt), pt(gripEnd), Ink.of(DrillMotion.Colors.racketGrip), width: Shape.racketGrip * s)
            layer.fill(head, with: .color(frameInk.opacity(DrillMotion.Colors.racketStringsOpacity)))
            layer.stroke(head, with: .color(frameInk), lineWidth: Shape.racketRim * s)
        }
        if opacity < 1 {
            var behind = gc
            behind.opacity = opacity
            behind.drawLayer { layer in drawRacket(&layer) }
        } else {
            drawRacket(&gc)
        }
    }

    // MARK: - Balls

    /// The balls on top, turned by `rot` (a screen whose y points down turns
    /// by −rot); a tennis ball on its halo.
    private func balls(_ gc: inout GraphicsContext) {
        for ball in frame.balls where ball.visible {
            let centre = pt(ball.x, ball.y)
            let tennis = Ink.of(DrillMotion.Colors.tennis)
            if ball.kind == .tennis {
                disc(
                    &gc, centre, Shape.haloRadius * DrillMotion.ballRadius(.tennis) * s,
                    .radialGradient(
                        Gradient(colors: [tennis.opacity(Shape.haloOpacity), tennis.opacity(0)]),
                        center: centre, startRadius: 0, endRadius: Shape.haloRadius * DrillMotion.ballRadius(.tennis) * s
                    )
                )
            }
            var turned = gc
            turned.translateBy(x: centre.x, y: centre.y)
            turned.rotate(by: .radians(-ball.rot))
            let r = DrillMotion.ballRadius(ball.kind) * s
            let round = Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
            switch ball.kind {
            case .tennis:
                turned.fill(round, with: .color(tennis))
                var seams = Path()
                for side in [1.0, -1.0] {
                    seams.move(to: CGPoint(x: side * 0.74 * r, y: -0.62 * r))
                    seams.addCurve(
                        to: CGPoint(x: side * 0.74 * r, y: 0.62 * r),
                        control1: CGPoint(x: side * 0.22 * r, y: -0.22 * r),
                        control2: CGPoint(x: side * 0.22 * r, y: 0.22 * r)
                    )
                }
                turned.stroke(
                    seams, with: .color(Ink.of(DrillMotion.Colors.tennisSeam)),
                    style: StrokeStyle(lineWidth: 0.16 * r, lineCap: .round)
                )
            case .football:
                let patch = Ink.of(DrillMotion.Colors.footballPatch)
                turned.fill(round, with: .color(Ink.of(DrillMotion.Colors.football)))
                turned.stroke(round, with: .color(patch), lineWidth: 0.09 * r)
                var seams = Path()
                var pentagon = Path()
                for k in 0..<5 {
                    let a = -Double.pi / 2 + (Double(k) * 2 * Double.pi) / 5
                    let c = cos(a), d = sin(a)
                    let inner = CGPoint(x: 0.36 * r * c, y: 0.36 * r * d)
                    seams.move(to: inner)
                    seams.addLine(to: CGPoint(x: 0.9 * r * c, y: 0.9 * r * d))
                    if k == 0 { pentagon.move(to: inner) } else { pentagon.addLine(to: inner) }
                }
                pentagon.closeSubpath()
                turned.stroke(seams, with: .color(patch), style: StrokeStyle(lineWidth: 0.1 * r, lineCap: .round))
                turned.fill(pentagon, with: .color(patch))
            }
        }
    }

    // MARK: - Pens

    private func bone(
        _ gc: inout GraphicsContext, _ a: DrillMotion.Point, _ b: DrillMotion.Point,
        _ width: Double, _ paint: GraphicsContext.Shading
    ) {
        var path = Path()
        path.move(to: pt(a))
        path.addLine(to: pt(b))
        gc.stroke(path, with: paint, style: StrokeStyle(lineWidth: width * s, lineCap: .round))
    }

    private func disc(_ gc: inout GraphicsContext, _ centre: CGPoint, _ radius: Double, _ paint: GraphicsContext.Shading) {
        gc.fill(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)), with: paint)
    }

    private func line(
        _ gc: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ colour: Color,
        width: Double, cap: CGLineCap = .round
    ) {
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        gc.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: width, lineCap: cap))
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }

    /// The drawing's colours: motion.ts `COLORS`, the same in both app themes.
    private enum Ink {
        static func of(_ hex: UInt32, _ opacity: Double = 1) -> Color {
            Color(hex: hex).opacity(opacity)
        }
    }
}
