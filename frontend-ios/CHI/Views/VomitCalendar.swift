import SwiftUI

/// Month calendar of vomited, confirmed vomit-free and unrecorded days, with a button for today.
/// A vomit log always wins over a "no vomit" confirmation for the same day.
/// Days are "YYYY-MM-DD" strings in the device's time zone.
struct VomitCalendar: View {
    let vomits: [Vomit]
    let freeDays: Set<String>
    /// The day being saved; buttons are disabled meanwhile.
    let savingDay: String?
    let onToggle: (String) -> Void

    /// Any date in the month on show.
    @State private var month = Date.now

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    var body: some View {
        let calendar = Self.calendar
        let today = DateCoding.formatDay(.now)
        let counts = Dictionary(grouping: vomits) { DateCoding.formatDay($0.timestamp) }.mapValues(\.count)

        VStack(alignment: .leading, spacing: 14) {
            todayButton(today: today, vomited: counts[today] != nil)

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
                ForEach(Array(cells(calendar).enumerated()), id: \.offset) { _, date in
                    if let date {
                        let key = DateCoding.formatDay(date)
                        dayCell(date, key: key, number: calendar.component(.day, from: date), count: counts[key] ?? 0, today: today)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }

            HStack(spacing: 14) {
                Label("Vomited", systemImage: "drop.fill").foregroundStyle(.orange)
                Label("No vomit", systemImage: "checkmark").foregroundStyle(.green)
                Text("Plain: not recorded").foregroundStyle(.secondary)
            }
            .font(.caption)
            .labelStyle(LegendLabelStyle())
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func todayButton(today: String, vomited: Bool) -> some View {
        if vomited {
            Text("A vomit is logged for today.").font(.subheadline)
        } else {
            let free = freeDays.contains(today)
            Button {
                // Read the clock again: the screen may have been open since yesterday.
                onToggle(DateCoding.formatDay(.now))
            } label: {
                Label(free ? "No vomit today (undo)" : "No vomit today", systemImage: free ? "checkmark.circle.fill" : "circle")
                    .frame(maxWidth: .infinity)
                    // Color.primary, not .primary: the latter is the button's tint, too pale to read.
                    .foregroundStyle(Color.primary)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(free ? .green : .accentColor)
            .disabled(savingDay != nil)
        }
    }

    private func monthButton(_ title: String, systemImage: String, by offset: Int) -> some View {
        Button {
            month = Self.calendar.date(byAdding: .month, value: offset, to: month) ?? month
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    private func dayCell(_ date: Date, key: String, number: Int, count: Int, today: String) -> some View {
        let free = count == 0 && freeDays.contains(key)
        let future = key > today
        let status = count > 0 ? "\(count) vomit\(count == 1 ? "" : "s")" : free ? "no vomit" : "not recorded"
        let day = date.formatted(date: .long, time: .omitted)
        return Button {
            onToggle(key)
        } label: {
            VStack(spacing: 1) {
                Text("\(number)").font(.subheadline.weight(count > 0 ? .semibold : .regular))
                if count > 0 {
                    Text("×\(count)").font(.caption2)
                } else if free {
                    Image(systemName: "checkmark").font(.caption2)
                }
            }
            .foregroundStyle(future ? .tertiary : .primary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                count > 0 ? Color.orange.opacity(0.35) : free ? Color.green.opacity(0.2) : .clear,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay {
                if key == today {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!future && count == 0 && savingDay == nil)
        .accessibilityLabel(future ? day : "\(day), \(status)")
        .accessibilityRemoveTraits(future || count > 0 ? .isButton : [])
    }

    /// The month's days, after a nil for each weekday before the 1st.
    private func cells(_ calendar: Calendar) -> [Date?] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let days = calendar.range(of: .day, in: .month, for: start)
        else { return [] }
        let blanks = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: blanks) + days.map { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
    }
}

/// Coloured icon with readable text.
private struct LegendLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.foregroundStyle(Color.primary)
        }
    }
}
