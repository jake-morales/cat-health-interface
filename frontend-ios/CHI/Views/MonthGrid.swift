import SwiftUI

/// One month of days with buttons to change month, starting at the month of `showing` and following
/// it when it changes. `cell` draws a day
/// from its date and day number; cells should be at least 44 points high.
struct MonthGrid<Cell: View>: View {
    /// Nil leaves the month to the buttons.
    let showing: Date?
    @ViewBuilder let cell: (Date, Int) -> Cell

    /// Any date in the month on show.
    @State private var month: Date

    init(showing: Date? = nil, @ViewBuilder cell: @escaping (Date, Int) -> Cell) {
        self.showing = showing
        self.cell = cell
        _month = State(initialValue: showing ?? .now)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    var body: some View {
        let calendar = calendar

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                monthButton("Previous month", systemImage: "chevron.left", by: -1)
                monthButton("Next month", systemImage: "chevron.right", by: 1)
                    .disabled(calendar.isDate(month, equalTo: .now, toGranularity: .month))
            }

            // Not a LazyVGrid: in a List row its height changes as days scroll in and out of view,
            // which makes the list stutter at the bottom.
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + i) % 7])
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(Array(weeks(calendar).enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 4) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                            Group {
                                if let date {
                                    cell(date, calendar.component(.day, from: date))
                                } else {
                                    Color.clear.frame(height: 44)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .onChange(of: showing) { _, date in
            if let date { month = date }
        }
    }

    private func monthButton(_ title: String, systemImage: String, by offset: Int) -> some View {
        Button {
            month = calendar.date(byAdding: .month, value: offset, to: month) ?? month
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    /// The month's weeks, each with 7 entries; nil for days outside the month.
    private func weeks(_ calendar: Calendar) -> [[Date?]] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let days = calendar.range(of: .day, in: .month, for: start)
        else { return [] }
        let blanks = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: blanks)
        cells += days.map { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }
}

/// Coloured icon with readable text, for calendar legends.
struct LegendLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.foregroundStyle(Color.primary)
        }
    }
}
