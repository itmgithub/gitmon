//
//  CommitGraph.swift
//  GitKit
//

/// Arranges commits in lanes, for a diagram of branches and merges next to
/// the history.
///
/// Feed it the commits in the order of the history (newest first, a commit
/// always before its parents). It remembers which lanes are open, so the
/// history can be added page by page.
public struct CommitGraph: Sendable {

    /// What to draw next to one commit. Lanes are numbered from the left.
    public struct Row: Sendable, Hashable {
        /// The lane with the dot of the commit.
        public var lane: Int
        /// Lanes that come from newer commits and end in the dot.
        public var incoming: [Int]
        /// Lanes that leave the dot, one for each parent.
        public var outgoing: [Int]
        /// Lanes of other branches that pass by.
        public var passing: [Int]

        /// The number of lanes this row needs.
        public var width: Int { ([lane] + incoming + outgoing + passing).max()! + 1 }
    }

    /// The commit each lane is waiting for; nil for a lane that is free.
    private var lanes: [String?] = []

    public init() {}

    public mutating func add(_ commit: GitCommitInfo) -> Row {
        let incoming = lanes.indices.filter { lanes[$0] == commit.id }
        let passing = lanes.indices.filter { lanes[$0] != nil && lanes[$0] != commit.id }
        for lane in incoming { lanes[lane] = nil }

        let lane = incoming.first ?? freeLane()
        var outgoing: [Int] = []
        for parent in commit.parentIDs {
            // Branches with the same parent come together in one lane.
            let parentLane = lanes.firstIndex(of: parent) ?? (outgoing.isEmpty ? lane : freeLane())
            if parentLane == lanes.count { lanes.append(nil) }
            lanes[parentLane] = parent
            if !outgoing.contains(parentLane) { outgoing.append(parentLane) }
        }
        return Row(lane: lane, incoming: incoming, outgoing: outgoing, passing: passing)
    }

    /// The leftmost lane that is free, or a new one.
    private func freeLane() -> Int { lanes.firstIndex(of: nil) ?? lanes.count }
}
