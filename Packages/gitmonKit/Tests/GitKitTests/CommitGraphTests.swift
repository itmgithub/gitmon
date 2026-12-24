//
//  CommitGraphTests.swift
//  GitKitTests
//

import Foundation
import Testing
@testable import GitKit

@Suite("Commit graph")
struct CommitGraphTests {

    /// Rows for commits written as `id: parent parent`.
    private func rows(_ commits: String...) -> [CommitGraph.Row] {
        var graph = CommitGraph()
        return commits.map { text in
            let parts = text.split(separator: ":"), parents = parts.count > 1 ? parts[1].split(separator: " ") : []
            return graph.add(GitCommitInfo(
                id: String(parts[0]), summary: "", message: "", authorName: "", authorEmail: "",
                date: .distantPast, parentIDs: parents.map(String.init)
            ))
        }
    }

    @Test func straightHistoryIsOneLane() {
        let expected: [CommitGraph.Row] = [
            .init(lane: 0, incoming: [], outgoing: [0], passing: []),
            .init(lane: 0, incoming: [0], outgoing: [0], passing: []),
            .init(lane: 0, incoming: [0], outgoing: [], passing: []),
        ]
        #expect(rows("c: b", "b: a", "a") == expected)
    }

    @Test func mergeSplitsAndComesTogether() {
        let expected: [CommitGraph.Row] = [
            .init(lane: 0, incoming: [], outgoing: [0, 1], passing: []),
            .init(lane: 1, incoming: [1], outgoing: [1], passing: [0]),
            // `a` is already expected in lane 1.
            .init(lane: 0, incoming: [0], outgoing: [1], passing: [1]),
            .init(lane: 1, incoming: [1], outgoing: [], passing: []),
        ]
        #expect(rows("m: b c", "c: a", "b: a", "a") == expected)
    }

    @Test func twoBranchesFromOneCommit() {
        let expected: [CommitGraph.Row] = [
            .init(lane: 0, incoming: [], outgoing: [0], passing: []),
            .init(lane: 1, incoming: [], outgoing: [0], passing: [0]),
            .init(lane: 0, incoming: [0], outgoing: [], passing: []),
        ]
        #expect(rows("x: a", "y: a", "a") == expected)
    }

    @Test func finishedLaneIsUsedAgain() {
        let result = rows("a", "c: b", "b")
        #expect(result.map(\.lane) == [0, 0, 0])
        #expect(result.map(\.width) == [1, 1, 1])
    }

    /// Every line that leaves a row must arrive in the next one.
    @Test func linesConnectBetweenRows() {
        let result = rows("m: n q", "q: p", "n: o p", "p: k", "o: l k", "l: k", "k")
        for (row, next) in zip(result, result.dropFirst()) {
            let leaving = Set(row.outgoing + row.passing), arriving = Set(next.incoming + next.passing)
            #expect(leaving == arriving)
        }
    }
}
