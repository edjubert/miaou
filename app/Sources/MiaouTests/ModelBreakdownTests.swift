import XCTest
@testable import Miaou

final class ModelBreakdownTests: XCTestCase {
    private func row(
        _ key: String,
        label: String? = nil,
        requests: Int,
        tokens: Int,
        cost: Double? = nil
    ) -> ModelRowReport {
        ModelRowReport(
            key: key,
            label: label ?? key,
            requests: requests,
            inputTokens: tokens,
            outputTokens: 0,
            cachedInputTokens: 0,
            totalTokens: tokens,
            costUsd: cost
        )
    }

    private func day(_ key: String, _ models: [(String, Int, Int)]) -> DayModelsReport {
        DayModelsReport(
            day: key,
            models: models.map { row($0.0, requests: $0.1, tokens: $0.2) }
        )
    }

    // MARK: - Table buckets

    func testBucketsKeepTheBiggestFiveAndMergeTheTail() {
        let rows = (1...7).map { index in
            row("m\(index)", requests: index, tokens: index * 1_000, cost: Double(index))
        }
        let buckets = ModelBreakdown.buckets(rows)
        XCTAssertEqual(buckets.count, 6)
        XCTAssertEqual(buckets.map(\.key), ["m7", "m6", "m5", "m4", "m3", ModelBreakdown.otherKey])
        XCTAssertFalse(buckets[0].isOther)
        let other = buckets[5]
        XCTAssertTrue(other.isOther)
        XCTAssertEqual(other.models, 2)
        XCTAssertEqual(other.requests, 3) // m1 + m2
        XCTAssertEqual(other.tokens, 3_000)
        XCTAssertEqual(other.costUsd ?? 0, 3.0, accuracy: 1e-9)
    }

    func testBucketsSortByTokensWhateverTheInputOrder() {
        let rows = [
            row("small", requests: 100, tokens: 10),
            row("big", requests: 1, tokens: 1_000),
            row("middle", requests: 5, tokens: 500),
        ]
        XCTAssertEqual(ModelBreakdown.buckets(rows).map(\.key), ["big", "middle", "small"])
        XCTAssertEqual(ModelBreakdown.topKeys(rows), ["big", "middle", "small"])
    }

    func testBucketsWithoutTailKeepEveryModel() {
        let rows = [row("a", requests: 2, tokens: 20), row("b", requests: 1, tokens: 10)]
        let buckets = ModelBreakdown.buckets(rows)
        XCTAssertEqual(buckets.count, 2)
        XCTAssertFalse(buckets.contains(where: \.isOther))
        XCTAssertEqual(buckets[0].value(metric: .requests), 2)
        XCTAssertEqual(buckets[0].value(metric: .tokens), 20)
    }

    /// Tail costs sum the estimates that exist: one unpriced model does not
    /// zero the bucket, and a tail without any estimate stays nil.
    func testOtherBucketCostSumsKnownEstimates() {
        let partially = (1...7).map { index in
            row("m\(index)", requests: 1, tokens: index * 10, cost: index == 1 ? nil : 1.0)
        }
        let other = ModelBreakdown.buckets(partially).last
        XCTAssertEqual(other?.isOther, true)
        XCTAssertEqual(other?.costUsd ?? 0, 1.0, accuracy: 1e-9)

        let unpriced = (1...7).map { index in
            row("m\(index)", requests: 1, tokens: index * 10, cost: nil)
        }
        XCTAssertNil(ModelBreakdown.buckets(unpriced).last?.costUsd)
    }

    // MARK: - Heatmap stacks

    func testStacksFillTheBusiestDayAndScaleTheOthers() {
        let days = [
            day("d1", [("a", 60, 600), ("b", 40, 400)]),
            day("d2", [("a", 30, 300)]),
        ]
        let stacks = ModelBreakdown.stacks(days: days, metric: .requests, topKeys: ["a", "b"], rows: 4)
        XCTAssertEqual(stacks.count, 2)
        XCTAssertEqual(stacks[0].value, 100)
        XCTAssertEqual(stacks[0].slices.reduce(0) { $0 + $1.squares }, 4)
        // 30 of 100 over four rows: one square.
        XCTAssertEqual(stacks[1].value, 30)
        XCTAssertEqual(stacks[1].slices.reduce(0) { $0 + $1.squares }, 1)
    }

    func testStacksSplitEachDayProportionally() {
        let days = [day("d1", [("a", 60, 600), ("b", 40, 400)])]
        let stacks = ModelBreakdown.stacks(days: days, metric: .requests, topKeys: ["a", "b"], rows: 4)
        let squares = Dictionary(uniqueKeysWithValues: stacks[0].slices.map { ($0.key, $0.squares) })
        // 2.4 and 1.6 squares: the largest remainder takes the last square.
        XCTAssertEqual(squares["a"], 2)
        XCTAssertEqual(squares["b"], 2)
        // Legend order is kept, so the stack reads the same every day.
        XCTAssertEqual(stacks[0].slices.map(\.key), ["a", "b"])
    }

    func testStacksMergeTheTailIntoTheOtherBucket() {
        let days = [day("d1", [("a", 50, 500), ("b", 30, 300), ("c", 20, 200)])]
        let stacks = ModelBreakdown.stacks(days: days, metric: .requests, topKeys: ["a"], rows: 4)
        XCTAssertEqual(stacks[0].slices.map(\.key), ["a", ModelBreakdown.otherKey])
        XCTAssertEqual(stacks[0].slices.reduce(0) { $0 + $1.squares }, 4)
    }

    func testStacksKeepEmptyDaysEmpty() {
        let days = [
            day("d1", [("a", 10, 100)]),
            DayModelsReport(day: "d2", models: []),
            day("d3", [("a", 0, 0)]),
        ]
        let stacks = ModelBreakdown.stacks(days: days, metric: .requests, topKeys: ["a"], rows: 7)
        XCTAssertEqual(stacks.map(\.day), ["d1", "d2", "d3"])
        XCTAssertTrue(stacks[1].isEmpty)
        XCTAssertTrue(stacks[1].slices.isEmpty)
        XCTAssertTrue(stacks[2].isEmpty)
        XCTAssertEqual(stacks[0].slices.reduce(0) { $0 + $1.squares }, 7)
    }

    func testStacksSwitchMetric() {
        let days = [day("d1", [("a", 1, 900)])]
        let tokens = ModelBreakdown.stacks(days: days, metric: .tokens, topKeys: ["a"], rows: 7)
        XCTAssertEqual(tokens[0].value, 900)
        XCTAssertEqual(tokens[0].slices.reduce(0) { $0 + $1.squares }, 7)
    }

    // MARK: - Quantization

    func testSquaresRoundWithAMinimumOfOne() {
        XCTAssertEqual(ModelBreakdown.squares(for: 0, peak: 100, rows: 7), 0)
        XCTAssertEqual(ModelBreakdown.squares(for: 1, peak: 100_000, rows: 7), 1)
        XCTAssertEqual(ModelBreakdown.squares(for: 100, peak: 100, rows: 7), 7)
        XCTAssertEqual(ModelBreakdown.squares(for: 50, peak: 100, rows: 7), 4)
        // Never more than the grid height, even with a skewed peak.
        XCTAssertEqual(ModelBreakdown.squares(for: 120, peak: 100, rows: 7), 7)
        XCTAssertEqual(ModelBreakdown.squares(for: 10, peak: 0, rows: 7), 0)
    }

    func testAllocateAlwaysUsesTheWholeColumn() {
        let allocated = ModelBreakdown.allocate(["a": 60, "b": 40], height: 4, order: ["a", "b"])
        XCTAssertEqual(allocated.map(\.key), ["a", "b"])
        XCTAssertEqual(allocated.reduce(0) { $0 + $1.squares }, 4)
        XCTAssertEqual(allocated.map(\.squares), [2, 2])

        // Many tiny buckets against one big one still fill the column.
        let skewed = ModelBreakdown.allocate(
            ["a": 1_000, "b": 1, "c": 1, "d": 1],
            height: 3,
            order: ["a", "b", "c", "d"]
        )
        XCTAssertEqual(skewed.reduce(0) { $0 + $1.squares }, 3)
        XCTAssertEqual(skewed.first?.squares, 3)
    }

    func testAllocateBreaksTiesDeterministicallyAndPutsOtherLast() {
        let tie = ModelBreakdown.allocate(["b": 1, "a": 1, "c": 1], height: 4, order: [])
        XCTAssertEqual(tie.map(\.key), ["a", "b", "c"])
        XCTAssertEqual(tie.reduce(0) { $0 + $1.squares }, 4)
        XCTAssertEqual(tie.first?.squares, 2)

        let withOther = ModelBreakdown.allocate(
            ["other": 50, "a": 50],
            height: 2,
            order: ["a"]
        )
        XCTAssertEqual(withOther.map(\.key), ["a", ModelBreakdown.otherKey])
        XCTAssertEqual(withOther.reduce(0) { $0 + $1.squares }, 2)

        XCTAssertTrue(ModelBreakdown.allocate([:], height: 4, order: []).isEmpty)
        XCTAssertTrue(ModelBreakdown.allocate(["a": 1], height: 0, order: ["a"]).isEmpty)
    }
}
