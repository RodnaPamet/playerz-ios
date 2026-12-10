import SwiftUI

/// A football pitch standing up (projectZ#750): side A's goal at the bottom,
/// side B's at the top, mown stripes and white lines. Drawn, not a picture, so
/// it scales with the space and reads in both themes.
struct LineupPitch: View {
    var body: some View {
        Canvas { c, size in
            let r = CGRect(origin: .zero, size: size)
            // Mown stripes.
            let stripes = 10
            for i in 0..<stripes {
                let h = r.height / CGFloat(stripes)
                c.fill(Path(CGRect(x: 0, y: CGFloat(i) * h, width: r.width, height: h)),
                       with: .color(i.isMultiple(of: 2) ? Color(hex: 0x2F8F4E) : Color(hex: 0x2A8247)))
            }
            let inset = r.insetBy(dx: r.width * 0.05, dy: r.height * 0.03)
            let lw = max(1.5, r.width * 0.006)
            let line = GraphicsContext.Shading.color(.white.opacity(0.85))
            c.stroke(Path(inset), with: line, lineWidth: lw)
            // Halfway line and centre circle.
            var half = Path()
            half.move(to: CGPoint(x: inset.minX, y: inset.midY))
            half.addLine(to: CGPoint(x: inset.maxX, y: inset.midY))
            c.stroke(half, with: line, lineWidth: lw)
            let cr = inset.width * 0.13
            c.stroke(Path(ellipseIn: CGRect(x: inset.midX - cr, y: inset.midY - cr, width: cr * 2, height: cr * 2)),
                     with: line, lineWidth: lw)
            c.fill(Path(ellipseIn: CGRect(x: inset.midX - lw * 1.5, y: inset.midY - lw * 1.5, width: lw * 3, height: lw * 3)),
                   with: line)
            // The boxes and goals, at both ends.
            for top in [true, false] {
                let boxW = inset.width * 0.56, boxH = inset.height * 0.13
                let sixW = inset.width * 0.26, sixH = inset.height * 0.05
                let goalW = inset.width * 0.16, goalH = inset.height * 0.018
                let y = top ? inset.minY : inset.maxY
                let box = CGRect(x: inset.midX - boxW / 2, y: top ? y : y - boxH, width: boxW, height: boxH)
                let six = CGRect(x: inset.midX - sixW / 2, y: top ? y : y - sixH, width: sixW, height: sixH)
                let goal = CGRect(x: inset.midX - goalW / 2, y: top ? y - goalH : y, width: goalW, height: goalH)
                c.stroke(Path(box), with: line, lineWidth: lw)
                c.stroke(Path(six), with: line, lineWidth: lw)
                c.stroke(Path(goal), with: line, lineWidth: lw)
            }
        }
        .accessibilityHidden(true)
    }
}
