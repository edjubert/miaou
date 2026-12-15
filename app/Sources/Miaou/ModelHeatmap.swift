import SwiftUI

/// Colors of the model heatmap: one per ranked model, gray for the tail.
enum ModelPalette {
    /// Muted tones, readable on the glass card in both appearances.
    static let ranked: [Color] = [
        Color(red: 0.95, green: 0.58, blue: 0.74),
        Color(red: 0.60, green: 0.66, blue: 0.98),
        Color(red: 0.38, green: 0.78, blue: 0.87),
        Color(red: 0.97, green: 0.67, blue: 0.38),
        Color(red: 0.50, green: 0.82, blue: 0.56),
    ]

    /// The gray bucket merging everything below the palette.
    static let other = Color.secondary.opacity(0.4)

    /// Colors keyed by bucket key: rank order for the palette, gray for the
    /// merged tail. The rank follows the table order, so a color always
    /// names the same model across the grid, the card and the table.
    static func colors(for buckets: [ModelBucket]) -> [String: Color] {
        var colors: [String: Color] = [:]
        var rank = 0
        for bucket in buckets {
            if bucket.isOther {
                colors[bucket.key] = other
            } else {
                colors[bucket.key] = ranked[rank % ranked.count]
                rank += 1
            }
        }
        return colors
    }
}

/// Rolling 30-day grid: one column per day, stacked squares colored by
/// model, the busiest day filling the whole column. Hovering a day dims the
/// others and shows its exact breakdown.
struct ModelHeatmapView: View {
    let days: [DayModelsReport]
    let models: [ModelRowReport]
    let metric: ModelMetric

    @State private var hoveredDay: String?

    private let spacing: CGFloat = 3
    private let maxSquare: CGFloat = 20

    private var rows: Int { ModelBreakdown.rows }
    private var buckets: [ModelBucket] { ModelBreakdown.buckets(models) }
    private var topKeys: [String] { ModelBreakdown.topKeys(models) }
    private var colors: [String: Color] { ModelPalette.colors(for: buckets) }
    private var stacks: [ModelDayStack] {
        ModelBreakdown.stacks(days: days, metric: metric, topKeys: topKeys)
    }

    /// Fixed height: the squares shrink to fit the available width.
    private var gridHeight: CGFloat {
        CGFloat(rows) * maxSquare + CGFloat(rows - 1) * spacing
    }

    var body: some View {
        let stacks = self.stacks
        GeometryReader { geometry in
            let square = squareSize(in: geometry.size, columns: stacks.count)
            let pitch = square + spacing
            let cardWidth = min(260, geometry.size.width)
            // The squares cap at `maxSquare`: center the row instead of
            // letting a wide window leave a gap on the right.
            let rowWidth = CGFloat(stacks.count) * square
                + CGFloat(max(stacks.count - 1, 0)) * spacing
            let originX = max(0, (geometry.size.width - rowWidth) / 2)
            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(stacks) { stack in
                        column(stack, square: square)
                            .opacity(hoveredDay == nil || hoveredDay == stack.day ? 1 : 0.3)
                            .onHover { inside in
                                if inside {
                                    hoveredDay = stack.day
                                } else if hoveredDay == stack.day {
                                    hoveredDay = nil
                                }
                            }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                if let index = stacks.firstIndex(where: { $0.day == hoveredDay }) {
                    card(for: stacks[index])
                        .frame(width: cardWidth)
                        .offset(
                            x: min(
                                max(0, originX + CGFloat(index) * pitch + square / 2 - cardWidth / 2),
                                max(0, geometry.size.width - cardWidth)
                            )
                        )
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.12), value: hoveredDay)
        }
        .frame(height: gridHeight)
    }

    /// One day: faint empty slots behind, the colored squares stacked from
    /// the bottom.
    private func column(_ stack: ModelDayStack, square: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: spacing) {
                ForEach(0..<rows, id: \.self) { _ in
                    cell(square: square, color: Color.primary.opacity(0.06))
                }
            }
            VStack(spacing: spacing) {
                ForEach(Array(filled(stack).enumerated()), id: \.offset) { _, key in
                    cell(square: square, color: colors[key] ?? ModelPalette.other)
                }
            }
        }
        .frame(height: gridHeight)
    }

    private func cell(square: CGFloat, color: Color) -> some View {
        RoundedRectangle(cornerRadius: max(2, square * 0.22))
            .fill(color)
            .frame(width: square, height: square)
    }

    /// Keys of the colored squares, bottom to top.
    private func filled(_ stack: ModelDayStack) -> [String] {
        stack.slices.flatMap { slice in Array(repeating: slice.key, count: slice.squares) }
    }

    private func squareSize(in size: CGSize, columns: Int) -> CGFloat {
        guard columns > 0 else { return maxSquare }
        let byWidth = (size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let byHeight = (size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)
        return max(4, min(maxSquare, min(byWidth, byHeight)))
    }

    /// Floating card: the day, its total, then one line per model.
    private func card(for stack: ModelDayStack) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(dayLabel(stack.day))
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 8)
                Text(valueText(stack.value))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            // Exact values, not the quantized squares: a tiny model may own
            // no square and still count in the day.
            let dayBreakdown = breakdown(of: stack.day)
            ForEach(dayBreakdown) { entry in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(colors[entry.key] ?? ModelPalette.other)
                        .frame(width: 8, height: 8)
                    Text(label(for: entry.key))
                        .font(.caption2)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(valueText(entry.value))
                        .font(.caption2)
                        .monospacedDigit()
                }
            }
            if dayBreakdown.isEmpty {
                Text(L10n.t("models.day.empty"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
    }

    /// One line of the hover card.
    private struct DayEntry: Identifiable {
        let key: String
        let value: Int

        var id: String { key }
    }

    /// Buckets of one day in legend order, gray tail last.
    private func breakdown(of day: String) -> [DayEntry] {
        guard let report = days.first(where: { $0.day == day }) else { return [] }
        let colored = Set(topKeys)
        var buckets: [String: Int] = [:]
        for model in report.models {
            let value = metric.value(requests: model.requests, tokens: model.totalTokens)
            guard value > 0 else { continue }
            let key = colored.contains(model.key) ? model.key : ModelBreakdown.otherKey
            buckets[key, default: 0] += value
        }
        let tail = buckets.keys
            .filter { !topKeys.contains($0) }
            .sorted { left, right in
                if left == ModelBreakdown.otherKey { return false }
                if right == ModelBreakdown.otherKey { return true }
                return left < right
            }
        return (topKeys.filter { buckets[$0] != nil } + tail)
            .map { DayEntry(key: $0, value: buckets[$0] ?? 0) }
    }

    private func label(for key: String) -> String {
        buckets.first(where: { $0.key == key })?.displayLabel ?? key
    }

    private func valueText(_ value: Int) -> String {
        switch metric {
        case .requests: return "\(value)"
        case .tokens: return formatTokens(Double(value))
        }
    }

    private func dayLabel(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = L10n.locale
        formatter.setLocalizedDateFormatFromTemplate("d MMM")
        return formatter.string(from: date)
    }
}

/// The Models tab: the 30-day grid, then the table behind its colors.
struct ModelsTabView: View {
    let dashboard: DashboardReport

    @AppStorage("modelMetric") private var metricRaw: String = ModelMetric.requests.rawValue

    private var metric: ModelMetric { ModelMetric(rawValue: metricRaw) ?? .requests }
    private var buckets: [ModelBucket] { ModelBreakdown.buckets(dashboard.modelRows) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                Text(L10n.t("models.chart.title"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Picker("", selection: $metricRaw) {
                    ForEach(ModelMetric.allCases) { metric in
                        Text(metric.title).tag(metric.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
            }
            if dashboard.modelRows.isEmpty {
                Text(L10n.t("models.empty"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ModelHeatmapView(
                    days: dashboard.modelDays,
                    models: dashboard.modelRows,
                    metric: metric
                )
                modelTable
            }
        }
    }

    private var modelTable: some View {
        let colors = ModelPalette.colors(for: buckets)
        let total = buckets.reduce(0) { $0 + $1.value(metric: metric) }
        return Table(buckets) {
            TableColumn(L10n.t("col.model")) { bucket in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(colors[bucket.key] ?? ModelPalette.other)
                        .frame(width: 9, height: 9)
                    Text(bucket.displayLabel)
                }
            }
            TableColumn(L10n.t("col.requests")) { bucket in
                Text("\(bucket.requests)").monospacedDigit()
            }
            TableColumn(L10n.t("col.tokens")) { bucket in
                Text(formatTokens(Double(bucket.tokens))).monospacedDigit()
            }
            TableColumn(L10n.t("col.cost")) { bucket in
                if let cost = bucket.costUsd {
                    Text(String(format: "%.2f %@", cost, dashboard.currency))
                        .monospacedDigit()
                }
            }
            TableColumn(L10n.t("col.share")) { bucket in
                Text(share(bucket, total: total)).monospacedDigit()
            }
        }
    }

    private func share(_ bucket: ModelBucket, total: Int) -> String {
        guard total > 0 else { return "—" }
        let value = bucket.value(metric: metric)
        return String(format: "%.0f%%", Double(value) / Double(total) * 100)
    }
}
