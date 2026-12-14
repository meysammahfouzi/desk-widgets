import SwiftUI

/// Digits drawn like an old digital clock: seven bars, lit or dim.
enum SevenSegment {
    enum Segment: CaseIterable {
        case top, upperLeft, upperRight, middle, lowerLeft, lowerRight, bottom
    }

    static func segments(for digit: Int) -> Set<Segment> {
        switch digit {
        case 0: return [.top, .upperLeft, .upperRight, .lowerLeft, .lowerRight, .bottom]
        case 1: return [.upperRight, .lowerRight]
        case 2: return [.top, .upperRight, .middle, .lowerLeft, .bottom]
        case 3: return [.top, .upperRight, .middle, .lowerRight, .bottom]
        case 4: return [.upperLeft, .upperRight, .middle, .lowerRight]
        case 5: return [.top, .upperLeft, .middle, .lowerRight, .bottom]
        case 6: return [.top, .upperLeft, .middle, .lowerLeft, .lowerRight, .bottom]
        case 7: return [.top, .upperRight, .lowerRight]
        case 8: return Set(Segment.allCases)
        case 9: return [.top, .upperLeft, .upperRight, .middle, .lowerRight, .bottom]
        default: return []
        }
    }

    /// The colon blinks once a second.
    static func colonLit(at date: Date) -> Bool {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) < 0.5
    }
}

/// One bar of a digit: a long hexagon between two points of the digit's box.
private struct SegmentBar: Shape {
    let segment: SevenSegment.Segment
    let thickness: CGFloat

    func path(in rect: CGRect) -> Path {
        let half = thickness / 2
        let left = rect.minX + half, right = rect.maxX - half
        let top = rect.minY + half, middle = rect.midY, bottom = rect.maxY - half
        let ends: (CGPoint, CGPoint)
        switch segment {
        case .top:        ends = (CGPoint(x: left, y: top), CGPoint(x: right, y: top))
        case .middle:     ends = (CGPoint(x: left, y: middle), CGPoint(x: right, y: middle))
        case .bottom:     ends = (CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom))
        case .upperLeft:  ends = (CGPoint(x: left, y: top), CGPoint(x: left, y: middle))
        case .upperRight: ends = (CGPoint(x: right, y: top), CGPoint(x: right, y: middle))
        case .lowerLeft:  ends = (CGPoint(x: left, y: middle), CGPoint(x: left, y: bottom))
        case .lowerRight: ends = (CGPoint(x: right, y: middle), CGPoint(x: right, y: bottom))
        }
        let (a, b) = ends
        let length = hypot(b.x - a.x, b.y - a.y)
        let along = CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
        let across = CGVector(dx: -along.dy, dy: along.dx)
        // A small gap keeps neighbouring bars apart at the joints.
        func point(_ distance: CGFloat, _ side: CGFloat) -> CGPoint {
            CGPoint(x: a.x + along.dx * distance + across.dx * side,
                    y: a.y + along.dy * distance + across.dy * side)
        }
        let gap: CGFloat = 0.6
        var path = Path()
        path.addLines([point(gap, 0), point(gap + half, half), point(length - gap - half, half),
                       point(length - gap, 0), point(length - gap - half, -half), point(gap + half, -half)])
        path.closeSubpath()
        return path
    }
}

/// "12:34" in seven-segment digits, slightly slanted.
struct SegmentTime: View {
    let text: String
    let colonLit: Bool
    let color: Color

    static let digitSize = CGSize(width: 21, height: 40)

    /// How wide the text is drawn: its digits and colons, 5 points apart.
    static func width(of text: String) -> CGFloat {
        text.reduce(0) { $0 + ($1.wholeNumberValue == nil ? 7 : digitSize.width) } + CGFloat(max(0, text.count - 1)) * 5
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, character in
                if let digit = character.wholeNumberValue {
                    self.digit(digit)
                } else {
                    colon
                }
            }
        }
        // Shear around the middle line, so the digits stay centred.
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.08, d: 1, tx: 0.08 * Self.digitSize.height / 2, ty: 0))
    }

    private func digit(_ value: Int) -> some View {
        let lit = SevenSegment.segments(for: value)
        return ZStack {
            ForEach(SevenSegment.Segment.allCases, id: \.self) { segment in
                SegmentBar(segment: segment, thickness: 5)
                    .fill(color.opacity(lit.contains(segment) ? 1 : 0.09))
            }
        }
        .frame(width: Self.digitSize.width, height: Self.digitSize.height)
    }

    private var colon: some View {
        VStack(spacing: 10) {
            ForEach(0..<2, id: \.self) { _ in
                Rectangle()
                    .fill(color.opacity(colonLit ? 1 : 0.09))
                    .frame(width: 5, height: 5)
            }
        }
        .frame(width: 7, height: Self.digitSize.height)
    }
}
