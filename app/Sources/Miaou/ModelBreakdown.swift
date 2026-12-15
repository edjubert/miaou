import Foundation

/// Metric the model views stack: requests (Vibe's model calls) or tokens.
enum ModelMetric: String, CaseIterable, Identifiable {
    case requests
    case tokens

    var id: String { rawValue }

    var title: String {
        switch self {
        case .requests: return L10n.t("models.metric.requests")
        case .tokens: return L10n.t("models.metric.tokens")
        }
    }

    /// Value of one model row in this metric.
    func value(requests: Int, tokens: Int) -> Int {
        switch self {
        case .requests: return requests
        case .tokens: return tokens
        }
    }
}

/// One colored slice of a day's stack: a model key, or the gray bucket that
/// merges the models beyond the palette.
struct ModelStackSlice: Equatable, Identifiable {
    let key: String
    let squares: Int

    var id: String { key }
}

/// A day column of the heatmap.
struct ModelDayStack: Equatable, Identifiable {
    let day: String
    /// Value of the day in the selected metric.
    let value: Int
    /// Bottom to top, in legend order.
    let slices: [ModelStackSlice]

    var id: String { day }

    var isEmpty: Bool { value == 0 }
}

/// One row of the model table, and one color of the heatmap.
struct ModelBucket: Equatable, Identifiable {
    let key: String
    /// Raw label reported by the CLI; empty when it could not attribute the
    /// completions to a model.
    let label: String
    let requests: Int
    let tokens: Int
    let costUsd: Double?
    /// How many models this bucket merges: 1 for a single model.
    let models: Int
    /// True for the gray bucket holding everything below the palette.
    let isOther: Bool

    var id: String { key }

    func value(metric: ModelMetric) -> Int { metric.value(requests: requests, tokens: tokens) }

    /// Localized name: the model alias, or "Other (n)" for the merged tail.
    var displayLabel: String {
        if isOther { return L10n.t("models.other", models) }
        return label.isEmpty ? L10n.t("models.unknown") : label
    }
}

/// Pure layout of the per-model views: which models get a color, and how
/// many squares of each column they fill. Kept apart from the views so the
/// quantization is testable without rendering.
enum ModelBreakdown {
    /// Colors the heatmap distinguishes; the rest of the period merges into
    /// one gray bucket.
    static let detailLimit = 5
    /// Key of the gray bucket merging the tail of the palette.
    static let otherKey = "other"
    /// Squares per column: the busiest day fills the whole column.
    static let rows = 7

    /// Models shown with their own color, biggest consumer first. The CLI
    /// already sorts by tokens; sorting again keeps the layout stable when
    /// a test or an older CLI hands rows in another order.
    static func topKeys(_ rows: [ModelRowReport], limit: Int = ModelBreakdown.detailLimit) -> [String] {
        rows.sorted { left, right in
            left.totalTokens != right.totalTokens
                ? left.totalTokens > right.totalTokens
                : left.key < right.key
        }
        .prefix(limit)
        .map(\.key)
    }

    /// Table rows: the colored models, then one bucket for the rest.
    static func buckets(_ rows: [ModelRowReport], limit: Int = ModelBreakdown.detailLimit) -> [ModelBucket] {
        let sorted = rows.sorted { left, right in
            left.totalTokens != right.totalTokens
                ? left.totalTokens > right.totalTokens
                : left.key < right.key
        }
        let head = sorted.prefix(limit).map { row in
            ModelBucket(
                key: row.key,
                label: row.label,
                requests: row.requests,
                tokens: row.totalTokens,
                costUsd: row.costUsd,
                models: 1,
                isOther: false
            )
        }
        let tail = sorted.dropFirst(limit)
        guard !tail.isEmpty else { return Array(head) }
        let costs = tail.compactMap(\.costUsd)
        return Array(head) + [
            ModelBucket(
                key: otherKey,
                label: "",
                requests: tail.reduce(0) { $0 + $1.requests },
                tokens: tail.reduce(0) { $0 + $1.totalTokens },
                costUsd: costs.isEmpty ? nil : costs.reduce(0, +),
                models: tail.count,
                isOther: true
            )
        ]
    }

    /// One stack per day of the axis. The busiest day fills `rows` squares
    /// and the others are scaled to it, so the grid keeps a constant height
    /// whatever the volumes; each day's squares are then split between its
    /// models proportionally, rounded to whole squares.
    static func stacks(
        days: [DayModelsReport],
        metric: ModelMetric,
        topKeys: [String],
        rows: Int = ModelBreakdown.rows
    ) -> [ModelDayStack] {
        let colored = Set(topKeys)
        // Per day: total value, and value per bucket (the tail merges).
        let values: [(total: Int, buckets: [String: Int])] = days.map { day in
            var total = 0
            var buckets: [String: Int] = [:]
            for model in day.models {
                let value = metric.value(requests: model.requests, tokens: model.totalTokens)
                guard value > 0 else { continue }
                total += value
                let key = colored.contains(model.key) ? model.key : otherKey
                buckets[key, default: 0] += value
            }
            return (total, buckets)
        }
        let peak = values.map(\.total).max() ?? 0
        return days.enumerated().map { index, day in
            let entry = values[index]
            let height = squares(for: entry.total, peak: peak, rows: rows)
            let slices = allocate(entry.buckets, height: height, order: topKeys)
                .filter { $0.squares > 0 }
                .map { ModelStackSlice(key: $0.key, squares: $0.squares) }
            return ModelDayStack(day: day.day, value: entry.total, slices: slices)
        }
    }

    /// Column height of a day: proportional to the busiest one, at least one
    /// square as soon as the day has usage.
    static func squares(for value: Int, peak: Int, rows: Int = ModelBreakdown.rows) -> Int {
        guard value > 0, peak > 0, rows > 0 else { return 0 }
        let scaled = (Double(value) / Double(peak) * Double(rows)).rounded()
        return min(rows, max(1, Int(scaled)))
    }

    /// Split `height` squares across buckets proportionally, using the
    /// largest remainder so the squares always add up to the column height.
    /// Buckets come back in legend order, the gray tail last.
    static func allocate(
        _ values: [String: Int],
        height: Int,
        order: [String]
    ) -> [(key: String, squares: Int)] {
        let total = values.values.reduce(0, +)
        guard total > 0, height > 0 else { return [] }
        let extras = values.keys
            .filter { !order.contains($0) }
            .sorted { left, right in
                if left == otherKey { return false }
                if right == otherKey { return true }
                return left < right
            }
        let keys = order.filter { values[$0] != nil } + extras
        var exact: [String: Double] = [:]
        var squares: [String: Int] = [:]
        for key in keys {
            let share = Double(values[key] ?? 0) / Double(total) * Double(height)
            exact[key] = share
            squares[key] = Int(share.rounded(.down))
        }
        var remaining = height - squares.values.reduce(0, +)
        // Largest fractional part first, then the bigger value, then the key
        // so equal shares never depend on dictionary order.
        let ranked = keys.sorted { left, right in
            let leftFraction = exact[left, default: 0] - Double(squares[left, default: 0])
            let rightFraction = exact[right, default: 0] - Double(squares[right, default: 0])
            if leftFraction != rightFraction { return leftFraction > rightFraction }
            let leftValue = values[left] ?? 0
            let rightValue = values[right] ?? 0
            if leftValue != rightValue { return leftValue > rightValue }
            return left < right
        }
        for key in ranked where remaining > 0 {
            squares[key, default: 0] += 1
            remaining -= 1
        }
        return keys.map { (key: $0, squares: squares[$0] ?? 0) }
    }
}
