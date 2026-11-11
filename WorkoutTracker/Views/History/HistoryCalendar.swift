import SwiftUI

/// A month of days with a mark on each day that has a workout. Tapping a day picks it, tapping it
/// again goes back to the whole month.
struct HistoryCalendar: View {
    /// The first day of the month shown.
    @Binding var month: Date
    @Binding var day: Date?
    /// Workouts per day, keyed by the start of the day.
    let counts: [Date: Int]
    /// Months that have workouts, newest first, for the month menu.
    let months: [(Date, Int)]
    /// The earliest and latest months the arrows can reach.
    let range: ClosedRange<Date>

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 12) {
            header
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .padding(16)
        .card(radius: 24)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                // Toggles rather than a picker: a menu drops a picker item's subtitle.
                ForEach(months, id: \.0) { item, count in
                    Toggle(isOn: Binding(get: { item == month }, set: { _ in show(month: item) })) {
                        Text(item.formatted(.dateTime.month(.wide).year()))
                        Text(counted(count, "workout"))
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(month.formatted(.dateTime.month(.wide).year()))
                        .font(.headline)
                        .foregroundStyle(.white)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }
                .contentShape(Rectangle())
            }
            .disabled(months.isEmpty)
            .accessibilityLabel("Month, \(month.formatted(.dateTime.month(.wide).year()))")

            Spacer()

            if !isCurrentMonth {
                Button("Today") { show(month: today) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
            }
            CircleIconButton(systemName: "chevron.left", size: 36) { step(-1) }
                .disabled(month <= range.lowerBound)
                .opacity(month <= range.lowerBound ? 0.35 : 1)
                .accessibilityLabel("Previous month")
            CircleIconButton(systemName: "chevron.right", size: 36) { step(1) }
                .disabled(month >= range.upperBound)
                .opacity(month >= range.upperBound ? 0.35 : 1)
                .accessibilityLabel("Next month")
        }
    }

    private func dayCell(_ date: Date) -> some View {
        let count = counts[date] ?? 0
        let isSelected = day == date
        let isToday = date == today
        return Button {
            day = isSelected ? nil : date
        } label: {
            VStack(spacing: 3) {
                Text(date.formatted(.dateTime.day()))
                    .font(.body.monospacedDigit().weight(count > 0 || isToday ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.black : isToday ? Theme.accent : count > 0 ? Color.white : Theme.tertiaryText)
                HStack(spacing: 3) {
                    ForEach(0..<min(count, 3), id: \.self) { _ in
                        Circle().frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
                .foregroundStyle(isSelected ? Color.black : Theme.accent)
            }
            // Up to 44 points, narrower when a list column leaves less than that per day.
            .frame(maxWidth: 44)
            .frame(height: 44)
            .background {
                if isSelected {
                    Circle().fill(Theme.accent)
                } else if count > 0 {
                    Circle().fill(Theme.raised)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(count == 0 ? "no workouts" : counted(count, "workout"))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Dates

    private var today: Date { calendar.startOfDay(for: .now) }

    private var isCurrentMonth: Bool {
        calendar.isDate(month, equalTo: .now, toGranularity: .month)
    }

    /// Weekday initials starting on the locale's first day of the week.
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// The month's days, padded at the start so the first one lands under its weekday. Each is
    /// the start of its day, as the counts are keyed: where daylight saving skips midnight on the
    /// first, the month starts at 1:00 and adding days to it would keep that hour.
    private var cells: [Date?] {
        guard let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading) + days.map { day in
            calendar.date(byAdding: .day, value: day - 1, to: month).map(calendar.startOfDay)
        }
    }

    private func step(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month) else { return }
        show(month: min(max(next, range.lowerBound), range.upperBound))
    }

    private func show(month date: Date) {
        let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
        if start != month {
            day = nil
            month = start
        }
    }
}
