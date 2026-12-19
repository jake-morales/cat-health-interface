import SwiftUI

/// One month of days with buttons to change month, starting at the current one. `cell` draws a day
/// from its date and day number; cells should be at least 44 points high.
struct MonthGrid<Cell: View>: View {
    @ViewBuilder let cell: (Date, Int) -> Cell

    /// Any date in the month on show.
    @State private var month = Date.now

    init(@ViewBuilder cell: @escaping (Date, Int) -> Cell) {
        self.cell = cell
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

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + i) % 7])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(Array(days(calendar).enumerated()), id: \.offset) { _, date in
                    if let date {
                        cell(date, calendar.component(.day, from: date))
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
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

    /// The month's days, after a nil for each weekday before the 1st.
    private func days(_ calendar: Calendar) -> [Date?] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let days = calendar.range(of: .day, in: .month, for: start)
        else { return [] }
        let blanks = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: blanks) + days.map { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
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
