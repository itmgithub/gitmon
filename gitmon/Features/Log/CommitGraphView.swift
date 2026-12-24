//
//  CommitGraphView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// The part of the branch diagram next to one commit. Rows without space
/// between them together form the whole diagram.
struct CommitGraphView: View {
    let row: CommitGraph.Row

    private static let laneWidth: CGFloat = 12
    /// More lanes would leave no room for the text; the rest share the last.
    private static let maximumLanes = 7
    private static let colors: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .brown]

    /// The width for a diagram with this many lanes.
    static func width(lanes: Int) -> CGFloat { CGFloat(min(max(lanes, 1), maximumLanes)) * laneWidth }

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2
            let dot = CGPoint(x: Self.x(of: row.lane), y: middle)
            func line(_ lane: Int, _ path: Path) {
                context.stroke(path, with: .color(Self.color(of: lane)), lineWidth: 2)
            }
            for lane in row.passing {
                line(lane, Path { $0.move(to: Self.point(lane, 0)); $0.addLine(to: Self.point(lane, size.height)) })
            }
            for lane in row.incoming { line(lane, Self.curve(from: Self.point(lane, 0), to: dot)) }
            for lane in row.outgoing { line(lane, Self.curve(from: dot, to: Self.point(lane, size.height))) }
            let circle = Path(ellipseIn: CGRect(x: dot.x - 4.5, y: dot.y - 4.5, width: 9, height: 9))
            context.fill(circle, with: .color(Self.color(of: row.lane)))
        }
        .accessibilityHidden(true) // the text of the commit says what matters
    }

    private static func x(of lane: Int) -> CGFloat { (CGFloat(min(lane, maximumLanes - 1)) + 0.5) * laneWidth }
    private static func point(_ lane: Int, _ y: CGFloat) -> CGPoint { CGPoint(x: x(of: lane), y: y) }
    private static func color(of lane: Int) -> Color { colors[lane % colors.count] }

    /// Leaves and arrives vertically, so lines of neighbouring rows connect.
    private static func curve(from start: CGPoint, to end: CGPoint) -> Path {
        let middle = (start.y + end.y) / 2
        return Path {
            $0.move(to: start)
            $0.addCurve(
                to: end, control1: CGPoint(x: start.x, y: middle), control2: CGPoint(x: end.x, y: middle)
            )
        }
    }
}
